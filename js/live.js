// Tidbits Live — web player. Join a Mac-hosted pub event by code, answer on your
// phone, watch your score. Mirrors the iOS/Android join and the LiveRoom contract
// (docs/LIVE-ROOM-CONTRACT.md). Self-managing full-screen overlay so it needs no
// changes to the main render loop; the big-screen QR points here (#/live/CODE).
import { FirebaseNet } from './firebase.js';
import { Identity } from './identity.js';
import { cleanPub, newRecap, observe as recapObserve, finish as recapFinish, tough as recapTough, toRemember as recapRemember, howDidYouKnowText } from './liverecap.js';

const S = { skewMS: 0, code: '', team: '', joined: false, joining: false, pub: null, meta: null,
            score: 0, wager: 0, jokerRound: null, blurred: false, submittedQid: null, chosen: null, error: '', local: {},
            liveAnswered: 0, liveCorrect: 0, talliedQid: null, recorded: false, recap: newRecap() };

// Wave C: flag if the player switches tab / backgrounds mid-question before submitting.
document.addEventListener('visibilitychange', () => {
  if (document.hidden && S.pub?.phase === 'question' && S.submittedQid !== S.pub?.qid) S.blurred = true;
});

// Live→profile bridge: feed the portable identity once when the night ends.
function recordIfEnded() {
  if (!S.joined || S.recorded) return;
  if (S.meta?.state !== 'ended' && S.pub?.phase !== 'ended') return;
  S.recorded = true;
  S.finalVenue = S.meta?.venue || '';   // the wrap outlives the room
  recapFinish(S.recap, S.score || 0);
  Identity.recordLiveGame(S.liveCorrect, S.liveAnswered);
  Identity.recordStanding(S.meta?.venue || '', S.score || 0);   // Wave E: per-venue season standing
  captureCoplayers();   // L5 social graph: remember who you played with
}

/// G7: group the room's joins into teams, the SAME rule as Swift LiveTeamRoster
/// and its C# mirror — fold surrounding space, case and runs of whitespace, but
/// NOT punctuation ("St. Elmo" and "St Elmo" are plausibly different tables, and
/// merging is destructive in a way splitting is not). The display name is the
/// LEADER's spelling; ties on joinedAt break on uid so every stack agrees.
function rosterTeams(teams) {
  const byKey = {};
  for (const [uid, t] of Object.entries(teams || {})) {
    const name = (t?.name || '');
    const key = name.trim().toLowerCase().split(/\s+/).filter(Boolean).join(' ');
    if (!key) continue;
    (byKey[key] ||= []).push({ uid, name, joinedAt: t?.joinedAt || 0 });
  }
  return Object.entries(byKey).map(([key, ms]) => {
    ms.sort((a, b) => (a.joinedAt - b.joinedAt) || (a.uid < b.uid ? -1 : 1));
    return { key, name: ms[0].name, size: ms.length };
  }).sort((a, b) => a.name.localeCompare(b.name));
}

/// G7: the teams already in the room, so a second phone at a table can JOIN it
/// instead of quietly starting a near-identical second team.
async function loadRoomTeams(code) {
  try {
    S.roomTeams = rosterTeams(await FirebaseNet.liveTeams(code));
  } catch { S.roomTeams = []; }
  drawTeams();
}

function teamsHTML() {
  if (!(S.roomTeams || []).length) return '';
  return `<div class="live-teams"><div class="live-teamshead">Already playing — tap to join your table</div>` +
    S.roomTeams.map(t => `<button class="live-teamchip" data-team="${esc(t.name)}">${esc(t.size > 1 ? `${t.name} · ${t.size}` : t.name)}</button>`).join('') +
    `</div>`;
}
// Only the list is redrawn, so the field being typed in keeps its text, focus and cursor.
function drawTeams() {
  const box = root?.querySelector('#live-teambox');
  if (!box) return;
  box.innerHTML = teamsHTML();
  // Tapping a team fills in the LEADER's spelling, which is what keeps the
  // table one row instead of two near-identical ones.
  box.querySelectorAll('[data-team]').forEach((b) => b.addEventListener('click', () => {
    S.team = b.dataset.team;
    const f = document.getElementById('live-team');
    if (f) f.value = S.team;
  }));
}

// L5: read the room roster once at night-end and stash the co-players (uid + name + venue),
// so the "Add the people you played with" surface can offer to connect with them.
async function captureCoplayers() {
  try {
    const teams = await FirebaseNet.liveTeams(S.code);
    const me = Identity.authUid, now = Date.now();
    const list = JSON.parse(localStorage.getItem('tidbits.coplayers') || '{}');
    for (const [uid, t] of Object.entries(teams || {})) {
      if (!uid || uid === me) continue;
      list[uid] = { uid, name: t?.name || 'Player', venue: S.meta?.venue || '', at: now };
    }
    const recent = Object.values(list).sort((a, b) => b.at - a.at).slice(0, 30);
    const obj = {}; for (const c of recent) obj[c.uid] = c;
    localStorage.setItem('tidbits.coplayers', JSON.stringify(obj));
    draw();
  } catch {}
}

export function recentCoplayers() {
  try { return Object.values(JSON.parse(localStorage.getItem('tidbits.coplayers') || '{}')).sort((a, b) => b.at - a.at); }
  catch { return []; }
}
let root = null, unsubs = [];

export function openLive(code = '') {
  S.code = (code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 4);
  // Pre-fill for an easy rejoin after a reload/restart (the anon uid persists,
  // so the team's score is intact). The Firebase SDK auto-reconnects a live
  // subscription through a transient drop with no action needed.
  try {
    if (!S.code) S.code = (localStorage.getItem('tidbits.live.code') || '');
    if (!S.team) S.team = (localStorage.getItem('tidbits.live.team') || '');
  } catch { /* private mode */ }
  injectStyles();
  if (!root) { root = document.createElement('div'); root.className = 'live-ov'; document.body.appendChild(root); }
  draw();
}

// Pure teardown — the router calls this when the hash leaves #/live. Idempotent.
export function closeLive() {
  if (!root && unsubs.length === 0) return;
  unsubs.forEach((u) => { try { u(); } catch {} }); unsubs = [];
  if (S.code && S.joined) FirebaseNet.liveLeave(S.code).catch(() => {});
  if (root) { root.remove(); root = null; }
  Object.assign(S, { joined: false, joining: false, pub: null, meta: null, score: 0, submittedQid: null, chosen: null, error: '' });
  resetRemote();
}
function resetRemote() {
  remoteUnsub?.(); remoteUnsub = null;
  remoteAckUnsub?.(); remoteAckUnsub = null;
  Object.assign(S, { remote: false, remotePaired: false, pairing: false, remotePin: '', remoteNote: '', sending: null });
}
let remoteUnsub = null, remoteAckUnsub = null;

// The host refused this phone's last command: back to pairing, where the PIN can be retyped.
function remoteRefused(ack) {
  if (!ack || ack.to !== FirebaseNet.uid || ack.id !== S.sentId) return;
  const code = S.code, pin = S.remotePin;
  resetRemote();
  Object.assign(S, { remote: true, code, remotePin: pin,
    error: ack.reason === 'rest' ? 'Too many wrong PINs. Try again in a minute.' : 'The host refused that PIN.' });
  draw();
}

async function join() {
  const team = (document.getElementById('live-team')?.value || '').trim();
  const code = (document.getElementById('live-code')?.value || '').trim().toUpperCase();
  if (code.length < 4) { S.error = 'Enter the 4-letter code from the screen.'; return draw(); }
  if (!team) { S.error = 'Enter a team name.'; return draw(); }
  S.code = code; S.team = team; S.joining = true; S.error = ''; draw();
  try {
    await FirebaseNet.liveJoin(code, team, { onError: (m) => { S.error = m; } });
    S.jokerRound = await FirebaseNet.liveJokerGet(code).catch(() => null);   // A2.14: a reload keeps the pick
    S.joined = true; S.joining = false;
    S.liveAnswered = 0; S.liveCorrect = 0; S.talliedQid = null; S.recorded = false;
    try { localStorage.setItem('tidbits.live.code', code); localStorage.setItem('tidbits.live.team', team); } catch { /* private mode */ }
    unsubs.push(FirebaseNet.liveOnMeta(code, (m) => {
      // F-010: a host RESTART on the same code is a new session whose
      // positional qids (r0q0…) collide with the old one — qid-keyed
      // submission state would leave this client "Locked in" on a question
      // it never answered. createdAt is the session identity.
      if (m && S.meta && m.createdAt !== S.meta.createdAt) {
        S.submittedQid = null; S.chosen = null; S.local = {}; S.blurred = false;
        S.liveAnswered = 0; S.liveCorrect = 0; S.talliedQid = null;
      }
      S.meta = m; recordIfEnded(); draw();
    }));
    unsubs.push(FirebaseNet.liveOnScore(code, (v) => {
      if (S.recorded && !(v > 0)) return;   // the host deleting the room at the end is not a zero on the wrap (the SDK hands back 0, not null)
      S.score = v; if (S.recorded) recapFinish(S.recap, v || 0); draw();
    }));   // a late score at the wrap still settles the last question
    unsubs.push(FirebaseNet.liveOnPub(code, (p) => {
      p = cleanPub(p);
      if (p && p.qid !== S.pub?.qid) { S.submittedQid = null; S.chosen = null; S.local = {}; S.blurred = false; S.error = ''; }   // Wave C: reset focus flag
      // Tick 33: speak in the HOST's clock. Every deadline on the wire is absolute, so a
      // browser whose clock is off counts down to the wrong moment.
      if (p && typeof p.now === 'number') S.skewMS = p.now - Date.now();
      S.pub = p;
      recapObserve(S.recap, p, S.score || 0);
      if (p && p.phase === 'reveal' && S.talliedQid !== p.qid) {   // tally MCQ accuracy at reveal
        S.talliedQid = p.qid;
        if (p.options && S.submittedQid === p.qid) { S.liveAnswered++; if (S.chosen === p.answerIndex) S.liveCorrect++; }
      }
      recordIfEnded(); draw();
    }));
    draw();
  } catch (e) {
    const match = e.shown ? await FirebaseNet.roomMeta(code).catch(() => null) : null;
    if (match && window.OnlineMatch) {
      if (match.state && match.state !== 'lobby') S.error = 'That match has already started.';
      else { history.replaceState(null, '', '#/play'); closeLive(); window.OnlineMatch.joinByCode(code, team); return; }
    }
    S.joining = false;
    if (!S.error) S.error = 'Couldn’t join. Check the code and your connection.';
    draw();
  }
}

async function submitAns(fields) {
  if (!S.pub || S.pub.phase !== 'question' || S.submittedQid === S.pub.qid || S.pub.locked) return;
  if (S.pub.wager) fields = { ...fields, wager: Math.max(0, Math.min(S.wager || 0, S.score || 0)) };   // Wave A: attach the stake
  if (S.blurred) fields = { ...fields, blurred: true };   // Wave C: flag mid-question tab-switch
  S.submittedQid = S.pub.qid; S.error = ''; draw();
  try { await FirebaseNet.liveSubmit(S.code, S.pub.qid, fields); }
  catch { S.submittedQid = null; S.chosen = null; S.error = 'Answer didn’t send — tap again.'; draw(); }
}
async function pick(i) { S.chosen = i; submitAns({ choice: i }); }
/// G1: buzz in. An EMPTY payload — on a buzz round the answer is said out loud to
/// the room, so all the wire needs is who was first, and the server stamps that.
async function buzz() { submitAns({}); }

// A2.14: the joker — ONE round of the night this table doubles, named before it
// starts. Offered only while the host says a round is still ahead (pub.jokerRounds);
// once the pick's round has begun it reads as played and cannot move.
function jokerHTML(p) {
  const rounds = p.jokerRounds || [];
  const cur = S.jokerRound;
  const playable = rounds.some(r => r.index === cur);
  if (cur != null && !playable) {
    return `<div class="live-joker played"><div class="live-joker-label">YOUR JOKER</div>
      <div class="live-sub">Played on Round ${cur + 1} — every point there counts double.</div></div>`;
  }
  if (!rounds.length) return '';
  return `<div class="live-joker"><div class="live-joker-label">YOUR JOKER${cur != null ? ` · Round ${cur + 1}` : ''}</div>
    <select id="live-joker" aria-label="Play your joker on a round">
      <option value=""${cur == null ? ' selected' : ''}>Pick a round to double…</option>
      ${rounds.map(r => `<option value="${r.index}"${r.index === cur ? ' selected' : ''}>${esc(r.title)}</option>`).join('')}
    </select>
    <div class="live-sub">Every point your table scores in that round counts double. Pick before it starts.</div></div>`;
}

// Wave A: the stake input on a wager question — bet 0…your score.
function wagerHTML() {
  const maxBet = Math.max(0, S.score || 0);
  const w = Math.min(S.wager || 0, maxBet);
  return `<div class="live-wager">
    <div class="live-wager-label">YOUR WAGER</div>
    ${maxBet === 0 ? `<div class="live-sub">No points to wager yet.</div>`
      : `<input id="live-wager-range" aria-label="Your wager" aria-valuetext="${w} of ${maxBet} points" type="range" min="0" max="${maxBet}" step="1" value="${w}">
         <div class="live-wager-val"><span id="live-wager-num">${w}</span> of ${maxBet} pts</div>`}
  </div>`;
}

function esc(s) { return String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c])); }

// Wave A: tick the countdown element to the host's deadline (self-clears when it's gone).
let _liveTimerInt = null;
function ensureLiveTimer() {
  if (_liveTimerInt) return;
  const tick = () => {
    const el = document.getElementById('live-timer');
    if (!el) { clearInterval(_liveTimerInt); _liveTimerInt = null; return; }
    const secs = Math.max(0, Math.ceil((+el.dataset.dl - (Date.now() + S.skewMS)) / 1000));
    el.textContent = secs >= 60 ? `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, '0')}` : `${secs}s`;
    el.style.color = secs <= 5 ? 'var(--color-coral-text)' : 'var(--color-ink)';
  };
  tick();
  _liveTimerInt = setInterval(tick, 500);
}

// What a screen reader hears when the room changes; said once per change.
let _said = '';
function sayRoom() {
  const p = S.pub;
  const region = document.getElementById('sr-live');
  if (!region || !S.joined || !p) return;
  const right = p.phase === 'reveal' && !p.poll && p.options ? p.options[p.answerIndex] : '';
  const text = p.phase === 'reveal' ? `Answer revealed.${right ? ` It is ${right}.` : ''}`
    : p.phase === 'question' ? (p.locked ? 'Answers locked.' : p.prompt || '') : '';
  if (text && text !== _said) { _said = text; region.textContent = text; }
}

function draw() {
  if (!root) return;
  sayRoom();
  // innerHTML destroys the focused control; put focus back on its replacement.
  const at = root.contains(document.activeElement) ? document.activeElement : null;
  const attr = at && ['data-opt', 'data-mv', 'data-team', 'data-key', 'data-rmt'].find((a) => at.hasAttribute(a));
  const key = at && (at.id ? `#${at.id}` : attr ? `[${attr}="${CSS.escape(at.getAttribute(attr))}"]` : null);
  root.innerHTML = S.remote ? remoteHTML() : (S.joined ? playHTML() : joinHTML());
  if (key) root.querySelector(key)?.focus({ preventScroll: true });
  if (S.remote) {
    root.querySelector('#rmt-go')?.addEventListener('click', remotePair);
    root.querySelectorAll('[data-rmt]').forEach((b) =>
      b.addEventListener('click', () => remoteSend(b.dataset.rmt)));
    root.querySelector('#live-x')?.addEventListener('click', () => { location.hash = '#/play'; });
    root.querySelector('#rmt-join')?.addEventListener('click', () => { resetRemote(); S.error = ''; draw(); });
    root.querySelector('#rmt-stop')?.addEventListener('click', () => { resetRemote(); S.error = ''; draw(); });
    return;
  }
  if (document.getElementById('live-timer')) ensureLiveTimer();
  mountMedia();
  mountPicture();
  const jk = document.getElementById('live-joker');   // A2.14: the joker pick
  if (jk) jk.onchange = async (e) => {
    const v = e.target.value === '' ? null : +e.target.value;
    if (v == null) return;
    S.jokerRound = v; draw();
    try { await FirebaseNet.liveJoker(S.code, v); }
    catch { S.error = 'Joker didn’t send — try again.'; draw(); }
  };
  const wr = document.getElementById('live-wager-range');   // Wave A: wager slider
  if (wr) wr.oninput = (e) => { S.wager = +e.target.value; const n = document.getElementById('live-wager-num'); if (n) n.textContent = e.target.value; e.target.setAttribute('aria-valuetext', `${e.target.value} of ${e.target.max} points`); };
  if (!S.joined) {
    root.querySelector('#live-join')?.addEventListener('click', join);
    root.querySelector('#live-hostrmt')?.addEventListener('click', () => { S.remote = true; S.error = ''; draw(); });
    root.querySelector('#live-code')?.addEventListener('input', (e) => {
      e.target.value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 4);
      // G7: look the room up as soon as the code is complete, so the teams are on
      // screen BEFORE the player commits to a name.
      S.code = e.target.value;
      if (e.target.value.length === 4) loadRoomTeams(e.target.value);
      else if ((S.roomTeams || []).length) { S.roomTeams = []; drawTeams(); }
    });
    root.querySelector('#live-team')?.addEventListener('input', (e) => { S.team = e.target.value; });
    drawTeams();
  }
  root.querySelector('#live-x')?.addEventListener('click', () => { location.hash = '#/play'; });
  root.querySelectorAll('[data-nailed]').forEach((b) => b.addEventListener('click', () => shareNailed(Number(b.dataset.nailed))));
  root.querySelectorAll('[data-opt]').forEach((b) => b.addEventListener('click', () => pick(+b.dataset.opt)));
  root.querySelector('#live-buzz')?.addEventListener('click', buzz);
  root.querySelectorAll('[data-add]').forEach((b) => b.addEventListener('click', async () => {   // L5 social graph
    await Identity.addFriend(b.dataset.add, b.dataset.name, ''); draw();
  }));

  const p = S.pub;
  root.querySelector('#live-range')?.addEventListener('input', (e) => {
    S.local.num = +e.target.value;
    e.target.setAttribute('aria-valuetext', `${S.local.num} ${p?.numeric?.unit || ''}`);
    const d = root.querySelector('#live-numval'); if (d) d.textContent = `${S.local.num}${p?.numeric?.unit ? ' ' + p.numeric.unit : ''}`;
  });
  root.querySelector('#live-text')?.addEventListener('input', (e) => { S.local.text = e.target.value; syncSubmit(); });
  root.querySelectorAll('.live-mv').forEach((b) => b.addEventListener('click', () => {
    const [pos, dir] = b.dataset.mv.split(':').map(Number);
    const order = S.local.order || (p.orderItems || []).map((_, i) => i);
    const n = pos + dir;
    if (n >= 0 && n < order.length) { [order[pos], order[n]] = [order[n], order[pos]]; S.local.order = order; draw(); }
  }));
  root.querySelectorAll('.live-sel').forEach((sel) => sel.addEventListener('change', (e) => {
    const i = +sel.dataset.key; const pairs = S.local.pairs || (p.matchKeys || []).map(() => -1);
    pairs[i] = +e.target.value; S.local.pairs = pairs; syncSubmit();
  }));
  root.querySelector('#live-add')?.addEventListener('click', () => {
    const t = (root.querySelector('#live-enum')?.value || '').trim();
    const items = S.local.enumItems || [];
    if (t && !items.some((x) => x.toLowerCase() === t.toLowerCase())) { items.push(t); S.local.enumItems = items; draw(); }
  });
  root.querySelector('#live-submit')?.addEventListener('click', () => {
    if (!p) return;
    if (p.numeric) submitAns({ number: S.local.num != null ? S.local.num : Math.round((p.numeric.min + p.numeric.max) / 2) });
    else if (p.orderItems) submitAns({ order: S.local.order || p.orderItems.map((_, i) => i) });
    else if (p.matchKeys) { const pairs = S.local.pairs || p.matchKeys.map(() => -1); if (pairs.some((v) => v < 0)) return; submitAns({ pairs }); }
    else if (p.enumTarget != null) { const items = S.local.enumItems || []; if (!items.length) return; submitAns({ list: items }); }
    else { const t = (root.querySelector('#live-text')?.value || '').trim(); if (t) submitAns({ text: t }); }
  });
}

/// G6 — the host's phone remote.
///
/// A SEPARATE surface, not a mode on the joiner, because a remote is not a
/// player: it has no team, no score, and must not be able to submit an answer.
/// Sharing the joiner's state machine would put an answer path one bug away from
/// a device that is standing next to the projector.
function remoteHTML() {
  if (!S.remotePaired) {
    return `<div class="live-card">
      <button id="live-x" class="live-x" aria-label="Close">✕</button>
      <div class="live-badge">HOST REMOTE</div>
      <h1>Drive the night</h1>
      <p class="live-sub">Enter your room code and the PIN from your laptop.</p>
      <label class="live-label" for="rmt-code">Room code</label>
      <input id="rmt-code" class="live-in live-codein" placeholder="CODE" maxlength="4" value="${esc(S.code)}" autocapitalize="characters" autocomplete="off">
      <label class="live-label" for="rmt-pin">PIN</label>
      <input id="rmt-pin" class="live-in live-codein" placeholder="PIN" maxlength="6" inputmode="numeric" value="${esc(S.remotePin)}">
      ${S.error ? `<div class="live-err" role="alert">${esc(S.error)}</div>` : ''}
      <button id="rmt-go" class="live-go" ${S.pairing ? 'disabled' : ''}>${S.pairing ? 'Pairing…' : 'Pair'}</button>
      <button id="rmt-join" class="live-hostrmt">Join as a player</button>
      <p class="live-sub" style="margin-top:14px">The PIN is on the host screen, not the projector — the room code alone cannot drive the show.</p>
    </div>`;
  }
  const p = S.pub || {};
  return `<div class="live-play">
    <div class="live-head"><div class="live-round">REMOTE · ${esc(S.code)}${p.round ? ` · ROUND ${p.round}` : ''}</div>
      <button id="live-x" class="live-x" aria-label="Close">✕</button></div>
    <div class="live-q">${esc(p.prompt || 'Waiting for the host…')}</div>
    ${p.phase === 'reveal' && p.options && typeof p.answerIndex === 'number'
      ? `<div class="live-rmtanswer">Answer: ${esc(p.options[p.answerIndex] || '')}</div>` : ''}
    <div class="live-rmtgrid">
      ${['reveal', 'next', 'skip', 'scores'].map((v) => `<button class="live-rmtbtn${S.sending === v ? ' sending' : ''}" data-rmt="${v}" aria-pressed="${S.sending === v}">${v[0].toUpperCase() + v.slice(1)}</button>`).join('')}
    </div>
    ${S.remoteNote ? `<div class="live-sub" role="status">${esc(S.remoteNote)}</div>` : ''}
    <button id="rmt-stop" class="live-hostrmt">Stop controlling</button>
  </div>`;
}

const within = (ms, work) => {
  let t;
  return Promise.race([work, new Promise((_, no) => { t = setTimeout(() => no(new Error('timeout')), ms); })]).finally(() => clearTimeout(t));
};

async function remotePair() {
  if (S.pairing) return;
  const code = (document.getElementById('rmt-code')?.value || '').trim().toUpperCase();
  const pin = (document.getElementById('rmt-pin')?.value || '').trim();
  S.code = code; S.remotePin = pin;
  if (code.length < 4) { S.error = 'Enter the 4-letter room code.'; return draw(); }
  if (pin.length < 6) { S.error = 'Enter the 6-digit PIN from your laptop.'; return draw(); }
  S.error = ''; S.pairing = true; draw();
  try {
    if (!(await within(8000, FirebaseNet.liveExists(code)))) throw new Error('no room');
    // Resume from the HOST's counter. A fresh remote that started at 1 would be
    // refused forever once the host had run anything.
    S.remoteId = await within(8000, FirebaseNet.liveRemoteLastId(code));
  } catch {
    if (!S.remote) return;
    S.pairing = false; S.error = 'Couldn’t reach the room. Try again.'; return draw();
  }
  if (!S.remote) return;   // closed while we waited
  S.pairing = false; S.remotePaired = true; S.sentId = null;
  remoteAckUnsub = FirebaseNet.liveOnRemoteAck(code, remoteRefused);
  remoteUnsub = FirebaseNet.liveOnPub(code, (p) => { p = cleanPub(p); if (p && typeof p.now === 'number') S.skewMS = p.now - Date.now(); S.pub = p; draw(); });
  draw();
}

async function remoteSend(verb) {
  if (S.sending) return;
  S.remoteId = (S.remoteId || 0) + 1;
  S.sending = verb; S.remoteNote = ''; S.sentId = S.remoteId; draw();
  try {
    await within(8000, FirebaseNet.liveRemoteSend(S.code, { id: S.remoteId, verb, pin: S.remotePin }));
    S.remoteNote = 'Sent';
  } catch {
    // The command did not land, so do NOT keep the id: reusing it next press is
    // correct, and advancing it would leave a gap the host silently skips past.
    S.remoteId -= 1;
    S.remoteNote = 'That did not send — try again.';
  }
  S.sending = null; draw();
}

// A3.14 — the twin of Swift/C# `LiveBreak`: whole minutes rounded UP (a host who says
// ten is not immediately shown nine), and the clock time the room actually acts on.
function breakMinutes(until) {
  if (!until) return null;
  const secs = until / 1000 - (Date.now() + S.skewMS) / 1000;
  if (secs <= 0) return null;
  // Nearest minute, not up: rounding up turned every slightly-slow clock in the room
  // into a different number (the projector said 10 and a joiner said 11).
  const mins = Math.round(secs / 60);
  return mins > 0 ? mins : null;
}
function breakClock(until) {
  if (!until || breakMinutes(until) == null) return '';
  return 'back at ' + new Date(until).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
}

function joinHTML() {
  return `<div class="live-card">
    <button id="live-x" class="live-x" aria-label="Close">✕</button>
    <div class="live-badge">TIDBITS LIVE</div>
    <h1>Join the game</h1>
    <p class="live-sub">Enter the code on the big screen.</p>
    <label class="live-label" for="live-code">Room code</label>
    <input id="live-code" class="live-in live-codein" placeholder="CODE" maxlength="4" value="${esc(S.code)}" autocapitalize="characters" autocomplete="off">
    <label class="live-label" for="live-team">Team name</label>
    <input id="live-team" class="live-in" placeholder="Your team name" value="${esc(S.team)}" maxlength="24">
    <div id="live-teambox"></div>
    ${S.error ? `<div class="live-err">${esc(S.error)}</div>` : ''}
    <button id="live-join" class="live-go" ${S.joining ? 'disabled' : ''}>${S.joining ? 'Joining…' : 'Join'}</button>
    <button id="live-hostrmt" class="live-hostrmt">I'm the host — use this phone as a remote</button>
  </div>`;
}

// L5: "Add the people you played with" — the freshly-captured co-players, minus those already added.
/** The wrap's learning payoff: tough ones nailed (with the share line), and what to remember. */
function recapHTML() {
  const t = recapTough(S.recap), r = recapRemember(S.recap);
  if (!t.length && !r.length) return '';
  const src = (e) => e.sourceTitle
    ? (e.sourceURL ? `<a class="live-source" href="${esc(e.sourceURL)}" target="_blank" rel="noopener">Learn more on Wikipedia · ${esc(e.sourceTitle)}</a>`
                   : `<span class="live-source">From Wikipedia · ${esc(e.sourceTitle)}</span>`) : '';
  return `<div class="live-recap">
    ${t.length ? `<h3>✨ Tough ones you nailed</h3>${t.map((e, i) => `<div class="live-recapcard">
      <div class="live-recapq">${esc(e.prompt)}</div><div class="live-recapa">You got it: ${esc(e.answer || '')}</div>
      <button class="live-recapshare" data-nailed="${i}">How did you know that? · Share</button></div>`).join('')}` : ''}
    ${r.length ? `<h3>🧠 Tidbits to remember</h3>${r.map((e) => `<div class="live-recapcard">
      <div class="live-recapq">${esc(e.prompt)}</div><div class="live-recapa">Answer: ${esc(e.answer || '')}</div>
      ${e.story ? `<div class="live-recapstory">${esc(e.story)}</div>` : ''}${src(e)}</div>`).join('')}` : ''}
  </div>`;
}

async function shareNailed(i) {
  const e = recapTough(S.recap)[i]; if (!e) return;
  const text = howDidYouKnowText(e);
  try {
    if (navigator.share) await navigator.share({ text });
    else { await navigator.clipboard.writeText(text); S.remoteNote = 'Copied — paste it to a friend.'; draw(); }
  } catch { /* the user dismissed the sheet */ }
}

function coplayersHTML() {
  const co = recentCoplayers().slice(0, 12);
  if (!co.length) return '';
  const rows = co.map((c) => {
    const added = Identity.isFriend(c.uid);
    return `<div style="display:flex;align-items:center;gap:10px;padding:8px 12px;background:var(--color-surface);border:2px solid var(--color-border);border-radius:12px;margin:4px 0">
      <span style="flex:1;font-weight:700">${esc(c.name)}</span>
      ${added ? `<span class="live-sub" style="margin:0;font-size:.85em">Added ✓</span>`
              : `<button data-add="${esc(c.uid)}" data-name="${esc(c.name)}" aria-label="Add ${esc(c.name)} as a friend" style="padding:6px 14px;min-height:44px;font:inherit;font-weight:800;border:2px solid var(--color-border);border-radius:10px;background:transparent;color:var(--color-ink);cursor:pointer">Add</button>`}
    </div>`;
  }).join('');
  return `<div style="margin:16px 0;max-width:340px;width:100%"><div class="live-sub" style="margin-bottom:6px">Add the people you played with</div>${rows}</div>`;
}

function playHTML() {
  const p = S.pub;
  const head = `<div class="live-head">
      <div><div class="live-team">${esc(S.team)}</div><div class="live-code2">CODE ${esc(S.code)}</div></div>
      <div class="live-score"><span>${S.score}</span><small>points</small></div>
      <button id="live-x" class="live-x" aria-label="Leave">✕</button>
    </div>`;

  if (!S.recorded && (!p || (S.meta && S.meta.state === 'lobby'))) {   // a torn-down room after the wrap is not a lobby
    return `<div class="live-play">${head}<div class="live-center"><div class="live-badge">YOU'RE IN</div>
      <h2>Waiting for the host to start…</h2><p class="live-sub">Keep this open — questions appear here.</p></div></div>`;
  }
  // S.recorded is STICKY: the host tears the room down when it closes the cockpit,
  // and a wrap keyed on the live frames alone vanished seconds after it was read.
  if (S.recorded || (p && p.phase === 'ended') || (S.meta && S.meta.state === 'ended')) {
    return `<div class="live-play">${head}<div class="live-center"><div class="live-badge">THAT'S A WRAP</div>
      <h2>Final score: ${S.score}</h2><p class="live-sub">Thanks for playing. ${esc(S.finalVenue ?? (S.meta?.venue || ''))}</p>
      ${recapHTML()}
      ${coplayersHTML()}
      <button id="live-x" class="live-go">Done</button></div></div>`;
  }

  const revealed = p.phase === 'reveal';
  const answered = S.submittedQid === p.qid;
  const status = revealed
    ? (p.poll ? `<div class="live-note ok">Thanks for voting — the room's pick is on the big screen.</div>`
              : `<div class="live-note ok">Answer revealed — check your score.</div>`)
    : (answered ? `<div class="live-note ok">Locked in — waiting for the reveal…</div>`
       : p.locked ? `<div class="live-note miss">Answers locked — pencils down!</div>`
       : `<div class="live-note">Answer below.</div>`);
  // Decision 060 (pictures): the small fallback shows at once; when the host
  // published the full picture as a room node, mountPicture() fetches it ONCE
  // and swaps the src. Nothing about a picture is re-sent on a state change.
  const picSrc = p.picture && P.key === `${p.qid}|${p.picture.url}` && P.objectURL ? P.objectURL : p.imageURL;
  const img = picSrc ? `<img id="live-picture" class="live-img" src="${esc(picSrc)}" alt="">` : '';
  // Decision 060: the clip slot. Filled AFTER the draw by mountMedia(), which
  // keeps one <audio>/<video> element alive across re-renders — innerHTML on
  // every state change would restart a playing clip.
  const media = p.media && p.phase !== 'ended' ? `<div id="live-media"></div>` : '';

  // A3.14: the room is on a break. The question is NOT left up — a table that stepped
  // outside should not come back to a stale prompt and answer it late.
  if (p.onBreak) {
    const mins = breakMinutes(p.breakUntil);
    const clock = breakClock(p.breakUntil);
    return `<div class="live-play">${head}
      <div class="live-breakcard">
        <div class="live-breakhead">${esc(mins == null ? 'Back in a moment' : mins === 1 ? 'Back in a minute' : `Back in ${mins} minutes`)}</div>
        <p class="live-sub">${clock ? `Grab a drink — ${esc(clock)}.` : 'Grab a drink — the next round is coming up.'}</p>
      </div></div>`;
  }
  return `<div class="live-play">${head}
    <div class="live-round">ROUND ${p.round} · ${esc(p.roundTitle)} — Q${p.qNum}/${p.qTotal}</div>
    ${p.letter ? `<div class="live-letter">EVERY ANSWER BEGINS WITH ${esc(String(p.letter).toUpperCase()[0])}</div>` : ''}
    ${p.points > 1 ? `<div class="live-worth">WORTH ${p.points} PTS</div>` : ''}
    ${img}
    ${media}
    <div class="live-q">${esc(p.prompt)}</div>
    ${!revealed && p.deadline ? `<div id="live-timer" data-dl="${p.deadline}" style="font-size:1.875rem;font-weight:900;text-align:center;margin:6px 0;font-variant-numeric:tabular-nums"></div>` : ''}
    ${!revealed && p.wager ? wagerHTML() : ''}
    ${jokerHTML(p)}
    ${S.error ? `<div class="live-err" role="alert">${esc(S.error)}</div>` : ''}
    ${answerHTML(p, revealed)}
    ${status}
    ${revealed && p.story ? `<div style="margin-top:12px;padding:12px 14px;border-radius:12px;background:var(--color-surface);line-height:1.5;color:var(--color-ink)">${esc(p.story)}</div>` : ''}
    ${revealed && p.source && p.source.title ? (p.source.url
      ? `<a class="live-source" href="${esc(p.source.url)}" target="_blank" rel="noopener">Learn more on Wikipedia · ${esc(p.source.title)} ↗</a>`
      : `<div class="live-source">From Wikipedia · ${esc(p.source.title)}</div>`) : ''}
  </div>`;
}

/** What is still needed before Submit can send, or '' when it can. */
function missing(p) {
  if (p.numeric || p.orderItems) return '';
  if (p.matchKeys) {
    const left = p.matchKeys.length - (S.local.pairs || []).filter((v) => v >= 0).length;
    return left ? `Match ${left} more` : '';
  }
  if (p.enumTarget != null) return (S.local.enumItems || []).length ? '' : 'Add at least one';
  return (S.local.text || '').trim() ? '' : 'Type an answer';
}
function syncSubmit() {
  const b = root?.querySelector('#live-submit');
  if (!b || !S.pub) return;
  const gap = missing(S.pub);
  b.disabled = !!gap; b.textContent = gap || 'Submit';
}

/** The right answer input for the question type. The host scores each on reveal. */
function answerHTML(p, revealed) {
  const locked = revealed || S.submittedQid === p.qid || p.locked === true;
  // G1: on a BUZZ round the whole answer UI is one big button, and the normal
  // options must be GONE — a player who can both buzz and pick an option has two
  // ways to answer and the host adjudicates the wrong one. The payload is empty
  // on purpose: the answer is spoken out loud, so the wire only carries who was
  // first, ordered by the SERVER stamp.
  // G5: the pick-a-category grid is up, so there is no live question. The answer
  // buttons must be GONE — leaving them left the room able to answer the previous
  // question while the host was waiting for a pick.
  if (p.phase === 'board' && p.board) {
    const b = p.board;
    const head = b.chooser ? `${esc(b.chooser)} picks` : 'Pick a category';
    const rows = (b.tiers || []).map(t =>
      `<div class="live-boardrow">` +
      (b.categories || []).map((_, i) =>
        `<span class="live-boardcell${(b.taken || []).includes(i + ':' + t) ? ' taken' : ''}">${t * 100}</span>`
      ).join('') + `</div>`).join('');
    return `<div class="live-board"><div class="live-boardhead">${head}</div>` +
           `<div class="live-boardcols">${(b.categories || []).map(c => `<span>${esc(c)}</span>`).join('')}</div>` +
           rows +
           `<div class="live-boardfoot">${b.remaining} left · ${b.points} points on the board</div></div>`;
  }
  if (p.buzz && !revealed) {
    return S.submittedQid === p.qid
      ? '<div class="live-buzzed">Buzzed — wait for the host</div>'
      : '<button id="live-buzz" class="live-buzz">BUZZ</button>';
  }
  const L = S.local;
  const gap = missing(p);
  const submit = locked ? '' : `<button id="live-submit" class="live-go" ${gap ? 'disabled' : ''}>${gap || 'Submit'}</button>`;
  if (p.options) {
    return `<div class="live-opts">${p.options.map((o, i) => {
      const chosen = S.chosen === i;
      const correct = revealed && !p.poll && p.answerIndex === i;
      const wrong = revealed && !p.poll && chosen && p.answerIndex !== i;
      const cls = ['live-opt', chosen ? 'chosen' : '', correct ? 'correct' : '', wrong ? 'wrong' : ''].join(' ');
      const mark = correct ? '<span class="opt-mark" aria-hidden="true">✓</span><span class="sr-only">, the right answer</span>'
        : wrong ? '<span class="opt-mark" aria-hidden="true">✕</span><span class="sr-only">, your answer</span>' : '';
      return `<button class="${cls}" data-opt="${i}" ${locked ? 'disabled' : ''}><span class="live-optnum">${i + 1}</span>${esc(o)}${mark}</button>`;
    }).join('')}</div>`;
  }
  if (p.numeric) {
    const n = p.numeric;
    const val = L.num != null ? L.num : Math.round((n.min + n.max) / 2);
    return `<div class="live-num" id="live-numval">${val}${n.unit ? ' ' + esc(n.unit) : ''}</div>
      <input id="live-range" class="live-range" aria-label="Your guess" aria-valuetext="${val} ${esc(n.unit || '')}" type="range" min="${n.min}" max="${n.max}" step="${n.step || 1}" value="${val}" ${locked ? 'disabled' : ''}>${submit}`;
  }
  if (p.orderItems) {
    const order = L.order || p.orderItems.map((_, i) => i);
    return `<div class="live-order">${order.map((idx, pos) =>
      `<div class="live-orow"><span class="live-onum">${pos + 1}.</span><span class="live-oname">${esc(p.orderItems[idx])}</span>${locked ? '' : `<button class="live-mv" data-mv="${pos}:-1" aria-label="Move ${esc(p.orderItems[idx])} up">▲</button><button class="live-mv" data-mv="${pos}:1" aria-label="Move ${esc(p.orderItems[idx])} down">▼</button>`}</div>`).join('')}</div>${submit}`;
  }
  if (p.matchKeys && p.matchValues) {
    const pairs = L.pairs || p.matchKeys.map(() => -1);
    return `<div class="live-match">${p.matchKeys.map((k, i) =>
      `<div class="live-mrow"><span>${esc(k)}</span><select class="live-sel" aria-label="${esc(k)}" data-key="${i}" ${locked ? 'disabled' : ''}><option value="-1">Choose…</option>${p.matchValues.map((v, vi) => `<option value="${vi}" ${pairs[i] === vi ? 'selected' : ''}>${esc(v)}</option>`).join('')}</select></div>`).join('')}</div>${submit}`;
  }
  if (p.enumTarget != null) {
    const items = L.enumItems || [];
    return `<p class="live-sub">Name as many as you can (${items.length}${p.enumTarget ? '/' + p.enumTarget : ''})</p>
      ${items.length ? `<div class="live-chips">${items.map(esc).join(' · ')}</div>` : ''}
      ${locked ? '' : `<div class="live-addrow"><input id="live-enum" aria-label="Add one" class="live-in" placeholder="Add one…"><button id="live-add" class="live-go">Add</button></div><button id="live-submit" class="live-go">Done</button>`}`;
  }
  return `<input id="live-text" aria-label="Your answer" class="live-in" placeholder="Type your answer" value="${esc(L.text || '')}" ${locked ? 'disabled' : ''}>${submit}`;
}

// Decision 060 (pictures): the full picture from the room node, fetched once per
// question and kept as an object URL; the small fallback in imageURL is what the
// player sees until it lands (and all a joiner without this code ever sees).
const P = { key: null, objectURL: null, loading: false };
function mountPicture() {
  const p = S.pub;
  const pic = p && p.picture;
  if (!pic || !pic.url.startsWith('room:')) { if (P.objectURL) { try { URL.revokeObjectURL(P.objectURL); } catch { /* gone */ } } Object.assign(P, { key: null, objectURL: null, loading: false }); return; }
  const key = `${p.qid}|${pic.url}`;
  if (P.key === key) return;
  if (P.objectURL) { try { URL.revokeObjectURL(P.objectURL); } catch { /* gone */ } }
  Object.assign(P, { key, objectURL: null, loading: true });
  FirebaseNet.liveMedia(S.code, pic.url.slice(5)).then((node) => {
    if (P.key !== key || !node || !node.b64) { P.loading = false; return; }
    const bin = atob(node.b64), buf = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
    P.objectURL = URL.createObjectURL(new Blob([buf], { type: node.mime || 'image/jpeg' }));
    P.loading = false;
    const el = document.getElementById('live-picture');
    if (el) el.src = P.objectURL;   // swap in place — no redraw, no flicker
  }).catch(() => { P.loading = false; });
}

// Decision 060: the clip a phone is offered. One element per (qid, url), kept
// across draws; the bytes of a `room:` clip are fetched ONCE, and only when the
// host presses Play or this player taps — an offer costs the room nothing until
// it is taken up. Nothing plays until the player taps: the host's cue readies the
// clip and positions it where the room is (A8.8).
const M = { key: null, el: null, objectURL: null, loading: false, error: '', startedFor: null };

function mountMedia() {
  const slot = document.getElementById('live-media');
  const p = S.pub;
  const m = p && p.media;
  if (!slot || !m || !m.url) { if (!slot) resetMedia(); return; }
  const key = `${p.qid}|${m.url}`;
  if (M.key !== key) { resetMedia(); M.key = key; }
  if (!M.el) {
    M.el = document.createElement('div');
    M.el.className = 'live-media';
    M.el.innerHTML = mediaShellHTML(m);
    M.el.querySelector('[data-media-play]')?.addEventListener('click', () => loadMedia(m, true));
  }
  slot.appendChild(M.el);
  // The host pressed Play — join in, once per cue.
  if (m.startedAt && M.startedFor !== m.startedAt) { M.startedFor = m.startedAt; loadMedia(m, false); }
}

function mediaShellHTML(m) {
  const size = m.bytes ? ` · ${m.bytes >= 1e6 ? (m.bytes / 1e6).toFixed(1) + ' MB' : Math.max(1, Math.round(m.bytes / 1000)) + ' KB'}` : '';
  const what = m.kind === 'video' ? 'Watch the clip' : 'Listen to the clip';
  const sub = m.startedAt ? 'Playing in the room now — tap to hear it here' : `${esc(m.name || '')}${size}`;
  return `<button class="live-mediabtn" data-media-play>${m.kind === 'video' ? '▶' : '♪'} ${what}<small>${sub}</small></button>`;
}

function resetMedia() {
  if (M.objectURL) { try { URL.revokeObjectURL(M.objectURL); } catch { /* gone */ } }
  Object.assign(M, { key: null, el: null, objectURL: null, loading: false, error: '', startedFor: null });
}

async function loadMedia(m, byTap) {
  if (!M.el || M.loading) return;
  const player = M.el.querySelector('audio,video');
  if (player) { startMedia(player, m, byTap); return; }
  M.loading = true;
  const btn = M.el.querySelector('[data-media-play]');
  if (btn) { btn.disabled = true; btn.innerHTML = `Loading clip…`; }
  let src = m.url;
  try {
    if (src.startsWith('room:')) {
      const node = await FirebaseNet.liveMedia(S.code, src.slice(5));
      if (!node || !node.b64) throw new Error('missing');
      const bin = atob(node.b64), buf = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
      M.objectURL = URL.createObjectURL(new Blob([buf], { type: node.mime || m.mime || '' }));
      src = M.objectURL;
    }
  } catch {
    M.loading = false;
    if (btn) { btn.disabled = false; btn.innerHTML = `Clip unavailable — the room hears it from the host<small>tap to retry</small>`; }
    return;
  }
  const el = document.createElement(m.kind === 'video' ? 'video' : 'audio');
  el.controls = true; el.preload = 'auto'; el.src = src;
  if (m.kind === 'video') { el.playsInline = true; el.setAttribute('playsinline', ''); }
  el.addEventListener('loadedmetadata', () => seekToRoom(el, m), { once: true });
  M.el.innerHTML = ''; M.el.appendChild(el);
  M.loading = false;
  startMedia(el, m, byTap);
}

function startMedia(el, m, byTap) {
  if (!byTap) return;   // the host's cue readies the clip; only a tap plays it
  seekToRoom(el, m);
  const r = el.play(); if (r && r.catch) r.catch(() => { /* the control stays on screen */ });
}

// Where the room is in the clip, if the host has started it — so a late tap
// joins the song mid-way instead of starting it over.
function seekToRoom(el, m) {
  if (!m.startedAt) return;
  const offset = (Date.now() - m.startedAt) / 1000;
  if (offset > 1 && Number.isFinite(el.duration) && offset < el.duration - 0.5) el.currentTime = offset;
}

function injectStyles() {
  if (document.getElementById('live-styles')) return;
  const s = document.createElement('style');
  s.id = 'live-styles';
  s.textContent = `
  .live-ov{position:fixed;inset:0;z-index:9999;background:var(--color-bg);color:var(--color-ink);display:flex;flex-direction:column;overflow-y:auto;-webkit-overflow-scrolling:touch}
  .live-card{margin:auto;max-width:420px;width:calc(100% - 40px);padding:28px;text-align:center}
  .live-badge{display:inline-block;font-weight:900;letter-spacing:.08em;font-size:.8rem;color:var(--on-coral);background:var(--color-primary);padding:5px 12px;border-radius:999px;border:2.5px solid var(--color-border)}
  .live-card h1,.live-center h2{font-weight:900;margin:14px 0 4px;color:var(--color-ink);overflow-wrap:break-word}
  .live-sub{color:var(--color-ink-soft);margin:0 0 18px}
  .live-in{display:block;width:100%;box-sizing:border-box;margin:10px 0;padding:14px 16px;font:inherit;font-size:1.1rem;border:2.5px solid var(--color-border);border-radius:14px;background:var(--color-surface);font-weight:700;color:var(--color-ink)}
  .live-codein{text-align:center;letter-spacing:.4em;font-size:1.6rem;font-weight:900;font-family:ui-monospace,monospace}
  .live-go{margin-top:12px;width:100%;padding:15px;font:inherit;font-size:1.1rem;font-weight:900;color:var(--on-coral);background:var(--color-primary);border:2.5px solid var(--color-border);border-radius:16px;box-shadow:4px 4px 0 var(--color-shadow);cursor:pointer}
  .live-go:disabled{opacity:.6;cursor:default}
  .live-rmtbtn.sending{transform:translate(4px,4px);box-shadow:none;opacity:.7}
  .live-err{color:var(--color-coral-text);font-weight:700;margin:6px 0}
  .live-x{position:absolute;top:16px;right:16px;width:44px;height:44px;border-radius:999px;border:2.5px solid var(--color-border);background:var(--color-surface);font-weight:900;cursor:pointer;color:var(--color-ink)}
  .live-wager{margin:10px 0;padding:12px;border-radius:12px;background:color-mix(in srgb,var(--color-primary) 14%,var(--tint-base))}
  .live-wager-label{font-weight:800;font-size:.8rem;color:var(--color-coral-text);letter-spacing:.04em}
  .live-joker{margin:10px 0;padding:10px 12px;border:2px solid var(--color-border);border-radius:12px;background:color-mix(in srgb,var(--color-yellow) 14%,var(--tint-base))}
  .live-joker.played{background:var(--color-bg-deep);border-style:dashed}
  .live-joker-label{font-weight:800;font-size:.8rem;color:var(--color-coral-text);letter-spacing:.04em}
  .live-joker select{display:block;width:100%;margin:6px 0;padding:8px;min-height:44px;font:inherit;font-weight:700;border:2px solid var(--color-border);border-radius:8px;background:var(--color-surface);color:var(--color-ink)}
  .live-wager input[type=range]{width:100%;margin:8px 0;accent-color:var(--color-primary)}
  .live-wager-val{font-weight:900;font-size:1.3rem;color:var(--color-ink)}
  .live-play{padding:16px;max-width:640px;width:100%;margin:0 auto;position:relative}
  .live-head{display:flex;align-items:center;flex-wrap:wrap;gap:12px;padding:6px 56px 14px 0}
  .live-team{font-weight:900;font-size:1.15rem;color:var(--color-ink)}
  .live-code2{font-family:ui-monospace,monospace;color:var(--color-ink-soft);font-weight:700;font-size:.8rem}
  .live-score{margin-left:auto;text-align:right;line-height:1}.live-score span{font-weight:900;font-size:1.8rem;color:var(--color-ink)}.live-score small{display:block;color:var(--color-ink-soft);font-weight:700}
  .live-round{font-weight:800;color:var(--color-ink-soft);letter-spacing:.03em;margin:8px 0}
  .live-letter{font-weight:900;color:var(--color-coral-text);letter-spacing:.04em;margin:-4px 0 8px}
  .live-board{margin:10px 0}
  .live-boardhead{font-weight:900;font-size:1.2rem;color:var(--color-coral-text);text-align:center;margin-bottom:8px}
  .live-boardcols{display:flex;gap:4px;margin-bottom:4px}
  .live-boardcols span{flex:1;min-width:0;text-align:center;font-size:.68rem;font-weight:800;color:var(--color-ink-soft);overflow-wrap:anywhere;hyphens:auto}
  .live-boardrow{display:flex;gap:4px;margin-bottom:4px}
  .live-boardcell{flex:1;text-align:center;padding:9px 0;border-radius:8px;background:var(--color-surface);color:var(--color-ink);border:2px solid var(--color-border);font:inherit;font-weight:900;min-height:44px}
  .live-boardcell.taken{opacity:.28;border-style:dashed}
  .live-boardfoot{text-align:center;font-weight:700;color:var(--color-ink-soft);margin-top:6px}
  .live-label{display:block;text-align:left;font-weight:800;font-size:.8rem;color:var(--color-ink-soft);margin:6px 0 0}
  .live-teams{margin:6px 0 2px}
  .live-teamshead{font-size:.72rem;font-weight:800;color:var(--color-ink-soft);margin-bottom:6px}
  .live-teamchip{display:inline-block;margin:0 6px 6px 0;padding:7px 12px;min-height:44px;border-radius:999px;border:2.5px solid var(--color-border);background:var(--color-surface);color:var(--color-ink);font:inherit;font-weight:800;cursor:pointer;font-size:.85rem}
  .live-hostrmt{display:block;width:100%;margin-top:10px;padding:11px;border:0;background:none;color:var(--color-ink-soft);font:inherit;font-weight:700;text-decoration:underline;cursor:pointer}
  .live-rmtgrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,8rem),1fr));gap:10px;margin-top:18px}
  .live-rmtbtn{padding:22px 10px;font:inherit;font-size:1.15rem;font-weight:900;color:var(--on-coral);background:var(--color-primary);border:2.5px solid var(--color-border);border-radius:16px;box-shadow:4px 4px 0 var(--color-shadow);cursor:pointer}
  .live-rmtanswer{margin-top:10px;font-weight:900;color:var(--color-mint-text)}
  .live-q{font-weight:900;font-size:1.5rem;line-height:1.25;color:var(--color-ink);margin:6px 0 20px;overflow-wrap:break-word}
  .live-opts{display:flex;flex-direction:column;gap:12px}
  .live-opt{display:flex;align-items:center;gap:12px;text-align:left;padding:16px;font:inherit;font-size:1.1rem;font-weight:800;color:var(--color-ink);background:var(--color-surface);border:2.5px solid var(--color-border);border-radius:16px;box-shadow:4px 4px 0 var(--color-shadow);cursor:pointer}
  /* G1: the buzz button is the whole screen's worth of target — the player is
     racing and watching the big screen, not hunting a small control. */
  .live-buzz{display:block;width:100%;padding:44px 0;font:inherit;font-size:2.6rem;font-weight:900;letter-spacing:.04em;color:var(--on-coral);background:var(--color-primary);border:2.5px solid var(--color-border);border-radius:20px;box-shadow:5px 5px 0 var(--color-shadow);cursor:pointer}
  .live-buzz:active{transform:translate(3px,3px);box-shadow:2px 2px 0 var(--color-shadow)}
  .live-buzzed{padding:34px 0;text-align:center;font-size:1.3rem;font-weight:900;color:var(--color-mint-text)}
  .live-opt:disabled{cursor:default}
  .live-opt.chosen{background:color-mix(in srgb,var(--color-accent) 18%,var(--tint-base))}
  .live-opt.correct{background:var(--color-mint);color:var(--on-mint)}
  .live-opt.wrong{background:var(--color-wrong-tint)}
  .live-optnum{display:inline-flex;width:1.625rem;height:1.625rem;align-items:center;justify-content:center;border-radius:8px;background:var(--color-ink);color:var(--color-on-ink);font-weight:900;font-size:.9rem;flex:none}
  .live-opt.correct .live-optnum{background:var(--ink-fixed);color:var(--paper-fixed)}
  .live-img{display:block;max-width:100%;max-height:260px;border-radius:12px;margin:6px 0}
  .live-media{margin:6px 0 12px}
  .live-media audio{display:block;width:100%}
  .live-media video{display:block;width:100%;max-height:260px;border-radius:12px;background:#000}
  .live-mediabtn{display:flex;flex-direction:column;align-items:flex-start;gap:2px;width:100%;padding:14px 16px;font:inherit;font-size:1.05rem;font-weight:900;text-align:left;color:var(--on-blue);background:var(--color-accent);border:2.5px solid var(--color-border);border-radius:16px;box-shadow:4px 4px 0 var(--color-shadow);cursor:pointer}
  .live-mediabtn small{font-weight:700;font-size:.8rem}
  .live-mediabtn:disabled{opacity:.7;cursor:default}
  .live-num{font-weight:900;font-size:1.8rem;color:var(--color-ink);text-align:center;margin:6px 0}
  .live-range{width:100%;margin:6px 0 12px}
  .live-order,.live-match{display:flex;flex-direction:column;gap:8px;margin-bottom:12px}
  .live-orow,.live-mrow{display:flex;align-items:center;flex-wrap:wrap;gap:8px;padding:10px 12px;border:2.5px solid var(--color-border);border-radius:12px;background:var(--color-surface)}
  .live-onum{font-weight:900;color:var(--color-ink-soft)}.live-oname{flex:1;min-width:0;font-weight:800;color:var(--color-ink);overflow-wrap:break-word}
  .live-mrow>span:first-child{flex:1;min-width:0;font-weight:800;color:var(--color-ink);overflow-wrap:break-word}
  .live-mv{width:44px;height:44px;border:2px solid var(--color-border);border-radius:8px;background:var(--color-surface);color:var(--color-ink);font-weight:900;cursor:pointer}
  .live-sel{padding:8px;min-height:44px;border:2px solid var(--color-border);border-radius:8px;font:inherit;font-weight:700;background:var(--color-surface);color:var(--color-ink);max-width:100%}
  .live-chips{font-weight:800;color:var(--color-ink);margin:6px 0}
  .live-addrow{display:flex;gap:8px;align-items:center}.live-addrow .live-in{margin:0}.live-addrow .live-go{width:auto;margin:0;padding:12px 18px}
  .live-source{display:block;margin-top:10px;text-align:center;font-weight:800;color:var(--color-blue-text);text-decoration:none}
  .live-recap{width:100%;max-width:560px;text-align:left;margin:14px auto 0}.live-recap h3{margin:14px 0 8px;font-size:1rem;font-weight:900;color:var(--color-ink)}
  .live-recapcard{background:var(--color-surface);border:2px solid var(--color-border);border-radius:12px;padding:12px 14px;margin-bottom:10px;box-shadow:3px 3px 0 var(--color-shadow)}
  .live-recapq{font-weight:800;color:var(--color-ink)}.live-recapa{margin-top:4px;color:var(--color-ink-soft);font-weight:700}.live-recapstory{margin-top:6px;color:var(--color-ink-soft);font-size:.92rem}
  .live-recap .live-source{text-align:left}.live-recapshare{margin-top:8px;background:none;border:0;padding:0;min-height:44px;color:var(--color-blue-text);font:inherit;font-weight:800;cursor:pointer;font-size:.92rem}
  .live-note{margin-top:18px;text-align:center;font-weight:800;color:var(--color-ink-soft)}
  .live-note.ok{color:var(--color-mint-text)}.live-note.miss{color:var(--color-coral-text)}
  .live-center{text-align:center;padding:40px 16px}`;
  document.head.appendChild(s);
}
