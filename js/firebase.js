// Online Quick Match over Firebase Realtime Database (Decision 040) — Android +
// web (Apple online rides GameKit, Decision 039). Firebase JS SDK is lazy-loaded
// from the CDN on first use so the offline/PWA path and initial load are
// untouched. Trust model matches local Trivia Night: a room code gates entry,
// each device runs its own engine over the shared question set and self-reports
// its score to a leader-elected coordinator. Anonymous auth gives each device a
// uid so Security Rules can scope writes; no accounts, no PII.
import { FIREBASE_CONFIG } from './firebase-config.js';
import { cleanPlayers, count } from './quiz.js';

const CLAIM_URL = 'https://tidbits-auth.benwilkoff.workers.dev/identity/claim';
const SDK = 'https://www.gstatic.com/firebasejs/10.12.2';
let _app, _db, _auth, _uid, _fns;

// In-flight guard. The old check was `if (_db) return _fns`, but `_db` is assigned
// near the START of initialisation and `_fns` only at the END, so a SECOND caller
// arriving in between got `undefined` back and every `const { db } = await ensure()`
// threw "Cannot destructure property 'db'". Nothing hit it while Firebase was only
// used from user-initiated actions, long after bootstrap — a share link is the first
// thing that calls it at page load, concurrently with Identity.bootstrap().
let _ensuring = null;

async function ensure() {
  if (_fns) return _fns;
  if (_ensuring) return _ensuring;
  _ensuring = ensureOnce();
  try {
    return await _ensuring;
  } catch (e) {
    _ensuring = null;         // let a later caller retry rather than wedging forever
    throw e;
  }
}

async function ensureOnce() {
  const [app, db, auth] = await Promise.all([
    import(`${SDK}/firebase-app.js`),
    import(`${SDK}/firebase-database.js`),
    import(`${SDK}/firebase-auth.js`),
  ]);
  _app = app.initializeApp(FIREBASE_CONFIG);
  _db = db.getDatabase(_app);
  _auth = auth.getAuth(_app);
  // Persist the session across reloads. getAuth defaults to local persistence, but be
  // explicit so a refresh always restores the signed-in user.
  try { await auth.setPersistence(_auth, auth.browserLocalPersistence); } catch {}
  // CRITICAL: wait for Firebase to restore any PERSISTED user (federated OR anon) before
  // deciding whether to create an anonymous one. Calling signInAnonymously() while a
  // Google/Apple user is persisted REPLACES it — a silent logout + a brand-new uid on every
  // page refresh (records stop sticking). Only mint an anon when nobody is signed in.
  await new Promise((resolve) => {
    const unsub = auth.onAuthStateChanged(_auth, (u) => { unsub(); resolve(u); });
  });
  if (_auth.currentUser) {
    _uid = _auth.currentUser.uid;
  } else {
    const cred = await auth.signInAnonymously(_auth);   // throws if the provider is disabled
    _uid = cred.user.uid;
  }
  _fns = { db, auth };
  return _fns;
}

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
function newCode() {
  let s = '';
  for (let i = 0; i < 4; i++) s += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
  return s;
}

// A waiting host refreshes its entry; one not refreshed for this long is abandoned.
const QUEUE_STALE_MS = 120000, QUEUE_BEAT_MS = 45000;
let _queue = null;   // { release } while this device's room is advertised

async function holdQueue(db, queueRef, roomId) {
  const gone = db.onDisconnect(queueRef);
  await gone.remove();
  const beat = setInterval(() => {
    db.runTransaction(queueRef, (cur) => (cur && cur.roomId === roomId ? { ...cur, ts: { '.sv': 'timestamp' } } : cur)).catch(() => {});
  }, QUEUE_BEAT_MS);
  let stop = () => {};
  const release = async (remove) => {
    clearInterval(beat); stop(); _queue = null;
    await gone.cancel().catch(() => {});
    if (remove) await db.runTransaction(queueRef, (cur) => (cur && cur.roomId === roomId ? null : cur)).catch(() => {});
  };
  _queue = { release };
  // Claimed or replaced: the entry is no longer ours to refresh or remove.
  stop = db.onValue(queueRef, (s) => { if (s.val()?.roomId !== roomId) release(false); });
}
async function dropQueue() { if (_queue) await _queue.release(true); }

export const FirebaseNet = {
  get uid() { return _uid; },
  available: true,

  // Portable player identity (players/{uid}) — see js/identity.js.
  async ensureUid() { await ensure(); return _uid; },
  async loadProfile(uid) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `players/${uid}`));
    return snap.exists() ? snap.val() : null;
  },
  async saveProfile(uid, profile) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `players/${uid}`), profile);
  },
  // One field (rename, avatar): a whole-object write would undo another device's games.
  async patchProfile(uid, patch) {
    const { db } = await ensure();
    await db.update(db.ref(_db, `players/${uid}`), patch);
  },
  // Read-modify-write on the server's copy. Returns the profile as committed.
  async transactProfile(uid, change) {
    const { db } = await ensure();
    const res = await db.runTransaction(db.ref(_db, `players/${uid}`), change, { applyLocally: false });
    return res.snapshot.val();
  },
  async deleteProfile(uid) {
    const { db } = await ensure();
    try { await db.remove(db.ref(_db, `players/${uid}`)); } catch { /* rules may forbid post-switch */ }
  },
  isSignedIn() { return !!(_auth && _auth.currentUser && !_auth.currentUser.isAnonymous); },
  currentEmail() { return (_auth && _auth.currentUser && _auth.currentUser.email) || null; },

  // Wave E: per-venue season standing (standings/{season}/{venue}/{uid}) — keyed by AUTH uid.
  // Tidbits Club entitlement (MONETIZATION §7). Read-only for clients; the Worker is the
  // sole writer. Scoped by the rule to the email-verified owner of {key}.
  async loadEntitlement(key) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `entitlements/${key}`));
    return snap.exists() ? snap.val() : null;
  },
  async loadStanding(path) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, path));
    return snap.exists() ? snap.val() : null;
  },
  async saveStanding(path, obj) {
    const { db } = await ensure();
    await db.set(db.ref(_db, path), obj);
  },

  // Social graph (L5): a private friends list under the owner-only playersPrivate bucket (no rule change).
  async loadFriends(uid) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `playersPrivate/${uid}/friends`));
    return snap.exists() ? snap.val() : {};
  },
  async setFriend(uid, friendUid, obj) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `playersPrivate/${uid}/friends/${friendUid}`), obj);
  },
  async removeFriend(uid, friendUid) {
    const { db } = await ensure();
    await db.remove(db.ref(_db, `playersPrivate/${uid}/friends/${friendUid}`));
  },

  // Saved quizzes (docs/QUIZ-CONTRACT.md §4/§5). Publishing is an EXPLICIT user
  // action, not a side effect of saving: a quiz you never share never leaves your
  // account. The bucket is world-readable so a share link opens for someone who
  // doesn't have the app -- which is the entire point of the mechanic.
  async publishQuiz(id, wire) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `quizzes/${id}`), wire);
    // A private index, so deleting the account reaches quizzes shared from other devices.
    try { await db.set(db.ref(_db, `playersPrivate/${_uid}/published/${id}`), true); } catch { /* the quiz is out either way */ }
  },
  async publishedQuizIds(uid) {
    const { db } = await ensure();
    // `quizzes` is the Apple apps' private sync shelf; any of those may have been shared too.
    const ids = [];
    for (const bucket of ['published', 'quizzes']) {
      const snap = await db.get(db.ref(_db, `playersPrivate/${uid}/${bucket}`));
      if (snap.exists()) ids.push(...Object.keys(snap.val()));
    }
    return ids;
  },
  async loadQuiz(id) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `quizzes/${id}`));
    return snap.exists() ? snap.val() : null;
  },

  // L5 async friend duels: a duel = one shared question set, both players answer on their own time.
  async createDuel(id, obj) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `duels/${id}`), obj);
  },
  async loadDuel(id) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `duels/${id}`));
    if (!snap.exists()) return null;
    const duel = snap.val();
    return { ...duel, players: cleanPlayers(duel.players) };
  },
  async submitDuelPlayer(id, uid, slot) {   // each player writes ONLY their own players/{uid} slot (rules)
    const { db } = await ensure();
    await db.set(db.ref(_db, `duels/${id}/players/${uid}`), slot);
  },
  async sendDuelInvite(toUid, duelId, obj) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `duelInbox/${toUid}/${duelId}`), obj);
  },
  async loadDuelInbox(uid) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `duelInbox/${uid}`));
    return snap.exists() ? snap.val() : {};
  },
  async clearDuelInvite(uid, duelId) {
    const { db } = await ensure();
    await db.remove(db.ref(_db, `duelInbox/${uid}/${duelId}`));
  },

  // Push token registry (docs/PUSH-CONTRACT.md) — owner-only, keyed by the AUTH uid,
  // because a token is per-device and a device authenticates as a uid. The web stores the
  // whole PushSubscription blob, which is what pywebpush needs back.
  async setPushToken(uid, platform, value) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `pushTokens/${uid}/${platform}`), value);
  },

  // Delete a node outright. Used only by account deletion, where a `set(null)` IS the
  // delete the rules see (docs: emailOwners/$key had to be taught to allow it).
  async removePath(path) {
    const { db } = await ensure();
    await db.remove(db.ref(_db, path));
  },

  // Firebase refuses to delete a federated account whose sign-in is not recent, so prove
  // it again BEFORE any record is removed. Anonymous accounts have nothing to re-prove.
  async reauthenticate() {
    const { auth } = await ensure();
    const user = _auth.currentUser;
    if (!user || user.isAnonymous) return;
    const apple = user.providerData.some((p) => p.providerId === 'apple.com');
    await auth.reauthenticateWithPopup(user, apple ? new auth.OAuthProvider('apple.com') : new auth.GoogleAuthProvider());
  },

  // Delete the credential itself, then return to a fresh anonymous session so the app
  // still has a uid to write with. App Store 5.1.1(v) and Play both require the account
  // to actually go, not just be signed out of. Throws so the UI can SAY it failed —
  // Apple rejects a delete affordance that silently no-ops.
  async deleteAuthUser() {
    const { auth } = await ensure();
    const user = _auth.currentUser;
    if (user) await auth.deleteUser(user);
    const cred = await auth.signInAnonymously(_auth);
    _uid = cred.user.uid;
    return _uid;
  },

  // Sign out of the federated account and return to a FRESH anonymous session (new uid).
  // The account's records stay in players/{accountUid}; signing back in restores them.
  async signOutUser() {
    const { auth } = await ensure();
    await auth.signOut(_auth);
    const cred = await auth.signInAnonymously(_auth);
    _uid = cred.user.uid;
    return _uid;
  },

  // Federated sign-in (Apple/Google). With allowDuplicateEmails on, each provider gets
  // its own uid even for the same email; identity keys the profile by the VERIFIED email
  // so both providers share records. Returns { uid, email }.
  async signInFederated(providerId) {
    const { auth } = await ensure();
    const provider = providerId === 'apple.com' ? new auth.OAuthProvider('apple.com') : new auth.GoogleAuthProvider();
    if (providerId === 'apple.com') { provider.addScope('email'); provider.addScope('name'); }
    const result = await auth.signInWithPopup(_auth, provider);
    _uid = result.user.uid;
    return { uid: _uid, email: result.user.email, displayName: result.user.displayName };
  },

  // Ownership proof for the email-keyed profile: emailOwners/{key} = the verified email.
  // The players/{key} write rule requires this to match auth.token.email.
  // The Worker proves the email first, so a wrong entry never locks its owner out; the
  // direct write covers a Worker that cannot be reached.
  async setEmailOwner(accountKey, email) {
    const { db } = await ensure();
    try {
      const body = await _auth.currentUser.getIdToken();
      if ((await fetch(CLAIM_URL, { method: 'POST', body, signal: AbortSignal.timeout(6000) })).ok) return;
    } catch { /* fall through */ }
    await db.set(db.ref(_db, `emailOwners/${accountKey}`), email);
  },

  // The Daily's global board (docs/DAILY-BOARD-CONTRACT.md): one write per player per day
  // to dailyBoard/{day}/{uid}. Keyed by the auth uid (rules: own-uid write only), NOT the
  // account key — a single device plays the Daily once; sign-in isn't required to compete.
  async submitDailyBoard(day, row) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `dailyBoard/${day}/${_uid}`), row);
  },

  // Live listener on a profile (cross-device sync). Returns an unsubscribe fn.
  onProfile(key, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `players/${key}`), (snap) => cb(snap.val()));
  },

  // Synced daily log (dayKey → score) — so "done today" + the archive follow the identity.
  async setDailyScore(key, day, score) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `dailyLog/${key}/${day}`), score);
  },
  async loadDailyLog(key) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `dailyLog/${key}`));
    return snap.exists() ? snap.val() : {};
  },

  // Quick Match: claim a waiting room via a transaction (first writer becomes
  // the joiner of an existing open room; otherwise create one and wait). Returns
  // { roomId, isLeader }.
  async quickMatch(name, { onError } = {}) {
    try {
      const { db } = await ensure();
      const queueRef = db.ref(_db, 'queue/mixed');
      let offset = 0;
      offset = await new Promise((done) => db.onValue(db.ref(_db, '.info/serverTimeOffset'),
        (s) => done(s.val() || 0), { onlyOnce: true }));
      let joinedRoom = null;
      // Try to grab the oldest waiting room id.
      await db.runTransaction(queueRef, (cur) => {
        joinedRoom = null;
        const fresh = cur && Date.now() + offset - cur.ts < QUEUE_STALE_MS;
        if (cur && cur.roomId && cur.host !== _uid && fresh) { joinedRoom = cur.roomId; return null; } // claim it
        return cur; // leave as-is; we'll create below
      });
      if (joinedRoom) return { roomId: joinedRoom, isLeader: false };
      // No open room — create one and advertise it.
      const roomId = newCode();
      const now = Date.now();
      await db.set(db.ref(_db, `rooms/${roomId}/meta`), { host: _uid, createdAt: now, state: 'lobby' });
      // A reused code still holds the last match's players.
      await db.remove(db.ref(_db, `rooms/${roomId}/players`)).catch(() => {});
      await db.set(db.ref(_db, `rooms/${roomId}/players/${_uid}`), { name: name || 'Player', score: 0, joinedAt: now });
      await db.set(queueRef, { roomId, host: _uid, ts: { '.sv': 'timestamp' } });
      await holdQueue(db, queueRef, roomId);
      return { roomId, isLeader: true };
    } catch (e) {
      onError && onError(authHint(e));
      throw e;
    }
  },

  // Join by explicit code (private match / friend room).
  async joinRoom(roomId, name) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `rooms/${roomId}/players/${_uid}`), { name: name || 'Player', score: 0, joinedAt: Date.now() });
    return { roomId, isLeader: false };
  },

  /** The meta of an online match room, or null when no match has that code. */
  async roomMeta(roomId) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `rooms/${roomId}/meta`));
    return snap.exists() ? snap.val() : null;
  },
  async liveExists(code) {
    const { db } = await ensure();
    return (await db.get(db.ref(_db, `live/${code}/meta`))).exists();
  },

  // Live roster (players node). Returns an unsubscribe fn.
  onRoster(roomId, cb) {
    const { ref, onValue } = _fns.db;
    const r = ref(_db, `rooms/${roomId}/players`);
    return onValue(r, (snap) => cb(cleanPlayers(snap.val())));
  },

  // Room meta (state machine: lobby → playing → finished, + question set).
  onMeta(roomId, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `rooms/${roomId}/meta`), (snap) => cb(snap.val() || {}));
  },
  async setMeta(roomId, patch) {
    if (patch.state === 'playing') await dropQueue();   // a friend who joined by code never claimed it
    const { ref, update } = _fns.db;
    await update(ref(_db, `rooms/${roomId}/meta`), patch);
  },

  async reportScore(roomId, score, done) {
    const { ref, update } = _fns.db;
    await update(ref(_db, `rooms/${roomId}/players/${_uid}`), { score, done: !!done });
  },

  async leave(roomId) {
    if (!_fns) return;
    await dropQueue();
    const { ref, remove } = _fns.db;
    try { await remove(ref(_db, `rooms/${roomId}/players/${_uid}`)); } catch { /* best effort */ }
  },

  // ---- Tidbits Live: join a Mac-hosted pub event (live/{code}) ----
  // Contract: docs/LIVE-ROOM-CONTRACT.md. The player owns teams/{uid} +
  // answers/{qid}/{uid}; the host owns meta/pub/scores.
  async liveJoin(code, teamName, { onError } = {}) {
    try {
      const { db } = await ensure();
      // The rules accept a team under any code, so a typo would wait forever.
      if (!(await db.get(db.ref(_db, `live/${code}/meta`))).exists()) {
        const missing = new Error('No game found for that code. Check the big screen.');
        missing.shown = missing.message;
        throw missing;
      }
      await db.set(db.ref(_db, `live/${code}/teams/${_uid}`), { name: teamName || 'Team', joinedAt: Date.now() });
      return { code, uid: _uid };
    } catch (e) { onError && onError(e.shown || authHint(e)); throw e; }
  },
  liveOnPub(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/pub`), (s) => cb(s.val()));
  },
  liveOnMeta(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/meta`), (s) => cb(s.val()));
  },
  liveOnScore(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/scores/${_uid}`), (s) => cb(count(s.val())));
  },
  async liveSubmit(code, qid, answer) {
    const { db } = await ensure();
    // `sv` is stamped by the SERVER so the host ranks by arrival at ONE clock.
    // Ranking by the phone's own clock handed the speed bonus to whichever table
    // had the fastest-running handset. `ts` stays: it is what this player saw.
    await db.set(db.ref(_db, `live/${code}/answers/${qid}/${_uid}`),
                 { ...answer, ts: Date.now(), sv: { '.sv': 'timestamp' } });
  },
  // Decision 060: fetch a clip the host wrote to the room ONCE (`room:<id>` in
  // pub.media). Returns {kind, mime, bytes, b64} or null. Read, never streamed:
  // a clip is fetched when someone means to play it, not on every state change.
  async liveMedia(code, id) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `live/${code}/media/${id}`));
    return snap.exists() ? snap.val() : null;
  },
  // L5 social graph: read the room roster once (uid → {name}) to capture co-players at night-end.
  // A2.14: play (or move) this table's joker — the round it doubles. Owned by the
  // table like its answers; the host locks it when the round starts.
  async liveJoker(code, round) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/jokers/${_uid}`), { round, ts: Date.now() });
  },
  async liveJokerGet(code) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `live/${code}/jokers/${_uid}`));
    return snap.exists() ? snap.val().round : null;
  },
  async liveTeams(code) {
    const { db } = await ensure();
    const snap = await db.get(db.ref(_db, `live/${code}/teams`));
    return snap.exists() ? snap.val() : {};
  },
  async liveLeave(code) {
    if (!_fns) return;
    const { ref, remove } = _fns.db;
    try { await remove(ref(_db, `live/${code}/teams/${_uid}`)); } catch { /* best effort */ }
  },

  /// G6: send one host-remote command. The remote REQUESTS; the desktop host
  /// reads `control`, checks the PIN and the id, and only then moves the show —
  /// this never writes `pub`, because two writers is how a room ends up seeing
  /// question 4 while the host reads question 5.
  async liveRemoteSend(code, cmd) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/control`), { ...cmd, from: _uid });
  },
  /// G6: the host's answer to a phone it refused.
  liveOnRemoteAck(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/remoteAck`), (s) => cb(s.val()), () => {});
  },
  /// G6: the host's last executed command id, so a reconnecting remote resumes
  /// from the HOST's counter instead of restarting at 1 (which the host would
  /// refuse forever, every id being <= what it has already run).
  async liveRemoteLastId(code) {
    const { db } = await ensure();
    // ONLY the id. `control` also carries the host's remote PIN, and the rules now hand
    // the whole node to the host alone — a readable control node was the keys to the show.
    const snap = await db.get(db.ref(_db, `live/${code}/control/id`));
    const v = snap.exists() ? snap.val() : null;
    return typeof v === 'number' ? v : 0;
  },

  // --- HOST side (this device opens live/{code} and owns meta/pub/scores) ---
  // The web can now HOST a casual Trivia Night on the same backend as Tidbits
  // Live (owner architecture). Mirrors LiveNightHost (Swift) + FirebaseNet
  // (Android). The rich Tidbits Live host stays macOS-only.
  async liveHostOpen(name, { onError } = {}) {
    try {
      const { db } = await ensure();
      const code = newCode();
      await db.set(db.ref(_db, `live/${code}/meta`),
        { host: _uid, createdAt: Date.now(), name: name || 'Trivia Night', venue: '', state: 'lobby' });
      return { code, uid: _uid };
    } catch (e) { onError && onError(authHint(e)); throw e; }
  },
  async livePublish(code, pub) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/pub`), pub);
  },
  async liveSetState(code, state) {
    const { db } = await ensure();
    await db.update(db.ref(_db, `live/${code}/meta`), { state });
  },
  async liveSetScore(code, uid, score) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/scores/${uid}`), Math.max(0, score | 0));
  },
  liveOnTeams(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/teams`), (s) => cb(s.val() || {}));
  },
  liveOnScores(code, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/scores`), (s) => cb(s.val() || {}));
  },
  liveOnAnswers(code, qid, cb) {
    const { ref, onValue } = _fns.db;
    return onValue(ref(_db, `live/${code}/answers/${qid}`), (s) => cb(s.val() || {}));
  },
  // Host-plays-too: the host registers as a team + answers under its own uid.
  async liveHostJoinAsTeam(code, name) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/teams/${_uid}`), { name: name || 'Host', joinedAt: Date.now() });
  },
  async liveHostAnswer(code, qid, choice) {
    const { db } = await ensure();
    await db.set(db.ref(_db, `live/${code}/answers/${qid}/${_uid}`), { choice, ts: Date.now(), sv: { '.sv': 'timestamp' } });
  },
  async liveClose(code) {
    if (!_fns) return;
    const { ref, remove } = _fns.db;
    try { await remove(ref(_db, `live/${code}`)); } catch { /* best effort */ }
  },
};

function authHint(e) {
  const msg = (e && e.message) || String(e);
  if (/configuration-not-found|operation-not-allowed|admin-restricted/i.test(msg)) {
    return 'Online play needs Anonymous sign-in enabled in Firebase (owner setup).';
  }
  return 'Couldn’t reach the match server. Check your connection.';
}
