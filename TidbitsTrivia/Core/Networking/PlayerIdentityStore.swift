import Foundation
import Network
#if canImport(GameKit)
import GameKit
#endif

/// The portable Tidbits player identity, live in the app. Bootstraps the shared
/// Firebase anonymous `uid` (the cross-platform profileId — now persisted across
/// launches via Keychain), loads or creates `players/{uid}`, and links the
/// platform-native identity (Game Center on Apple) into `playersPrivate/{uid}`.
/// The account feels native per platform (Game Center here) over ONE shared profile.
/// See `docs/PLAYER-IDENTITY-CONTRACT.md`.
@Observable
@MainActor
final class PlayerIdentityStore {
    static let shared = PlayerIdentityStore()

    private(set) var profileId: String?     // the shared Firebase anon uid
    private(set) var profile: PlayerIdentity.Profile? { didSet { cacheProfile() } }
    private var pending: [PlayerIdentity.PendingGame] = PlayerIdentityStore.stored(PlayerIdentityStore.pendingKey) ?? []
    private var synced = false          // the cloud profile was read cleanly
    private var bootstrapping = false
    private var flushing = false
    private var network: NWPathMonitor?
    private(set) var loaded = false
    /// True once the account is promoted from anonymous via a federated sign-in — then
    /// records roam + survive session loss. Persisted so it's known at next launch.
    private(set) var signedIn = UserDefaults.standard.bool(forKey: "tidbits.identity.signedIn")
    /// Surfaced to the sign-in UI so a failed Sign in with Apple is VISIBLE (not silently dropped).
    private(set) var authError: String?
    func reportAuthError(_ message: String?) { authError = message }

    private let db = FirebaseRTDB.shared

    private static let profileCacheKey = "tidbits.identity.profile"
    private static let pendingKey = "tidbits.identity.pendingGames"

    private init() { profile = Self.stored(Self.profileCacheKey) }

    private static func stored<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private func cacheProfile() {
        guard !screenshotSeeded, let profile, let data = try? JSONEncoder().encode(profile) else { return }
        UserDefaults.standard.set(data, forKey: Self.profileCacheKey)
    }
    private func savePending() {
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(pending.suffix(200))), forKey: Self.pendingKey)
    }
    private func withPending(_ p: PlayerIdentity.Profile, _ key: String) -> PlayerIdentity.Profile {
        pending.filter { $0.belongs(to: key) }.reduce(p) { PlayerIdentity.apply($1, to: $0) }
    }
    private func dropPending(_ key: String) {
        pending.removeAll { $0.belongs(to: key) }
        savePending()
    }

    /// Bootstrap again, or send what is queued, whenever the network comes back.
    private func watchNetwork() {
        guard network == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                let store = PlayerIdentityStore.shared
                if store.synced { await store.flush() } else { await store.bootstrap() }
            }
        }
        monitor.start(queue: .global(qos: .utility))
        network = monitor
    }

    /// Apply queued games to the server's profile. Anything that fails stays queued.
    private func flush() async {
        guard synced, !flushing, let key = profileId else { return }
        flushing = true
        defer { flushing = false }
        while let local = profile {
            let batch = pending.filter { $0.belongs(to: key) }
            guard !batch.isEmpty, profileId == key else { return }
            do {
                let saved: PlayerIdentity.Profile = try await db.transact(PlayerIdentity.publicPath(key)) { cloud in
                    cloud.map { server in batch.reduce(server) { PlayerIdentity.apply($1, to: $0) } } ?? local
                }
                let done = Set(batch.map(\.id))
                pending.removeAll { done.contains($0.id) }
                savePending()
                if profileId == key { profile = withPending(saved, key) }
            } catch {
                print("[Identity] games kept for later: \(error)")
                return
            }
        }
    }

    /// Ensure identity: stable anon uid → load/create profile → link native ids.
    /// Idempotent; safe to call at launch and again after Game Center authenticates.
    func bootstrap() async {
        if screenshotSeeded { return }   // never clobber a screenshot seed
        watchNetwork()
        guard !bootstrapping else { return }
        bootstrapping = true
        defer { bootstrapping = false }
        synced = false
        do {
            let uid = try await db.ensureAuth()
            // Signed in only when the token says so. A refreshed Apple token can omit the
            // email, so the persisted one still re-keys that session to the shared profile.
            let email = await db.isAnonymous() ? nil : await db.currentEmail() ?? Self.persistedEmail()
            if let email {                                      // signed in → key by verified email
                signedIn = true
                UserDefaults.standard.set(true, forKey: "tidbits.identity.signedIn")
                Self.persistEmail(email)
                let key = PlayerIdentity.accountKey(forEmail: email)
                profileId = key
                // A read that FAILS throws to the catch below; only a real absence creates.
                if let existing = try await db.get(PlayerIdentity.publicPath(key), as: PlayerIdentity.Profile.self) {
                    profile = withPending(existing, key)
                    try? await db.claimEmailKey(key, email: email)
                } else {                                        // migrate an older uid-keyed profile
                    let older = try await db.get(PlayerIdentity.publicPath(uid), as: PlayerIdentity.Profile.self)
                    let base = older.map { withPending($0, key) } ?? profile ?? Self.newProfile(name: Self.suggestedName())
                    profile = base
                    try? await db.claimEmailKey(key, email: email)
                    if (try? await db.put(PlayerIdentity.publicPath(key), base)) != nil { dropPending(key) }
                }
            } else {                                            // anonymous → key by uid
                signedIn = false
                UserDefaults.standard.set(false, forKey: "tidbits.identity.signedIn")
                profileId = uid
                if let existing = try await db.get(PlayerIdentity.publicPath(uid), as: PlayerIdentity.Profile.self) {
                    profile = withPending(existing, uid)
                } else {
                    let fresh = profile ?? Self.newProfile(name: Self.suggestedName())
                    profile = fresh
                    if (try? await db.put(PlayerIdentity.publicPath(uid), fresh)) != nil { dropPending(uid) }
                }
            }
            synced = true
            if let id = profileId { watch(id) }                 // (B) live name sync
            await flush()
            if signedIn { await syncDailyLog() }                 // (L2) pull the synced daily log
            await linkNativeIdentity()
            loaded = true
        } catch {
            // Offline: show the cached profile and write nothing until a clean read.
            if profile == nil { profile = Self.newProfile(name: Self.suggestedName()) }
            print("[Identity] bootstrap degraded: \(error)")
        }
    }

    /// Apple-native link: record the Game Center player id (owner-only) and adopt the
    /// GC alias as the display name while the profile still has its default name.
    /// Called from bootstrap AND from GameCenterManager once auth completes (async).
    func linkNativeIdentity() async {
        #if canImport(GameKit)
        guard let uid = profileId, GameCenterManager.shared.isAuthenticated else { return }
        let gc = GKLocalPlayer.local
        let gcID = gc.gamePlayerID
        guard !gcID.isEmpty else { return }
        // PATCH: a PUT here replaced the whole private node, friends and saved quizzes included.
        try? await db.patch(PlayerIdentity.privatePath(uid), ["gameCenterID": gcID])
        if let p = profile, p.name.hasPrefix("Player "), !gc.alias.isEmpty {
            await rename(gc.alias)
        }
        #endif
    }

    /// Record a finished game into the portable profile (rating + streak + stats).
    /// Called on every solo game; live games flow via the claim flow.
    /// `day` is the day a Daily was dealt, which may be yesterday by the time it ends.
    func recordGame(correct: Int, total: Int, live: Bool = false, day: String? = nil) async {
        guard total > 0 else { return }
        await record(correct: correct, total: total, live: live, liveNight: live, day: day)
    }

    /// Record a finished LIVE game — the bridge that makes "solo AND live feed one
    /// identity" real. Advances the cross-context streak (a live night, which also grants
    /// a freeze), counts the night, and nudges the rating from MCQ accuracy when available.
    func recordLiveGame(correct: Int, answered: Int) async {
        await record(correct: answered > 0 ? correct : 0, total: max(answered, 0), live: true, liveNight: true)
    }

    /// A game is queued as a change, not a new total: applied to the server's copy it
    /// survives being offline, and another device's games survive it.
    private func record(correct: Int, total: Int, live: Bool, liveNight: Bool, day: String? = nil) async {
        let game = PlayerIdentity.PendingGame(key: profileId, day: day ?? PlayerIdentity.todayString(),
                                              correct: correct, total: total, live: live, liveNight: liveNight)
        if let p = profile { profile = PlayerIdentity.apply(game, to: p) }
        pending.append(game)
        savePending()
        await flush()
    }

    /// Wave E: write this player's cumulative per-venue season standing after a live night.
    /// Keyed by the AUTH uid (the standings rule requires `auth.uid === $uid`); the $0
    /// GitHub-Actions cron aggregates these into the static cross-venue leaderboard.
    func recordStanding(venue: String, score: Int) async {
        let vk = PlayerIdentity.venueKey(venue)
        guard !vk.isEmpty, score > 0, let profile else { return }
        guard let authUid = await db.uid else { return }
        let path = PlayerIdentity.standingPath(season: PlayerIdentity.currentSeason(), venue: vk, uid: authUid)
        // A failed read must not restart the season total from this one night.
        let existing: PlayerIdentity.Standing?
        do { existing = try await db.get(path, as: PlayerIdentity.Standing.self) } catch { return }
        let s = PlayerIdentity.Standing(name: profile.name,
                                        score: (existing?.score ?? 0) + score,
                                        nights: (existing?.nights ?? 0) + 1,
                                        updatedAt: Int(Date().timeIntervalSince1970 * 1000))
        try? await db.put(path, s)
    }

    /// Push registry (docs/PUSH-CONTRACT.md): store this device's push token under the
    /// owner-only `pushTokens/{authUid}/{platform}` node so the reminders cron can reach
    /// it. Keyed by the AUTH uid (per-device), mirroring the standings/board writes.
    func savePushToken(_ token: String, platform: String) async {
        guard !token.isEmpty, let authUid = await db.uid else { return }
        try? await db.put("pushTokens/\(authUid)/\(platform)", token)
    }

    /// Turn reminders off — delete the token node (App Store 4.5.4: an in-app opt-out).
    func clearPushToken(platform: String) async {
        guard let authUid = await db.uid else { return }
        try? await db.delete("pushTokens/\(authUid)/\(platform)")
    }

    /// The Daily's global board (docs/DAILY-BOARD-CONTRACT.md): after finishing TODAY's
    /// Daily, write this player's one row so the hourly cron can rank the field. Keyed by
    /// the AUTH uid (the rule requires `auth.uid === $uid`), like standings. Archive replays
    /// of past days never write (they pass a non-nil dailyDay). Free — sign-in not required.
    func submitDailyBoard(summary: GameSummary) async {
        guard summary.mode == .daily, summary.dailyDay == nil else { return }   // today only
        guard let profile, let authUid = await db.uid else { return }
        let day = summary.playedDay ?? QuestionProvider.dayKey()
        // MUST match dailyQuestions' pick, or the marks string indexes a
        // different question list than the one the player answered.
        let allRows = CorpusDatabase.shared.orderedIDsWithCategory(categoryID: "mixed")
        let qids = DailyPick.pickBalanced(ids: allRows, day: day, categoryID: "mixed",
                                          count: GameMode.daily.questionCount)
        let ms = Int(summary.answered.reduce(0.0) { $0 + $1.secondsTaken } * 1000)
        let entry = DailyBoard.Entry(name: profile.name,
                                     avatarSeed: profile.avatarSeed,
                                     score: summary.score,
                                     correct: summary.correct,
                                     marks: DailyBoard.marks(answered: summary.answered, qids: qids),
                                     ms: ms,
                                     at: Int(Date().timeIntervalSince1970 * 1000))
        try? await db.put("dailyBoard/\(day)/\(authUid)", entry)
    }

    /// Sign in with Apple → key the profile by the verified email so Apple + Google (and
    /// every device) share one record set. Merges this device's anonymous activity into the
    /// email-keyed profile; the guard prevents ever re-merging. Called from the
    /// SignInWithAppleButton completion with the identity token + raw nonce.
    func linkApple(idToken: String, rawNonce: String, appleName: String? = nil, appleEmail: String? = nil) async {
        print("[Identity] linkApple entry — signedIn already \(signedIn)")
        guard !signedIn else { print("[Identity] linkApple no-op — already signed in"); return }   // already on a durable account — never re-merge the same records
        authError = nil
        do {
            let local = profile ?? Self.newProfile(name: Self.suggestedName())
            let res = try await db.signInWithApple(identityToken: idToken, rawNonce: rawNonce)
            print("[Identity] db.signInWithApple returned uid=\(res.uid) email=\(res.email ?? "nil")")
            // Apple shares the email ONLY on the first authorization. Capture it wherever it
            // appears — Firebase's response, the native credential, or Apple's identity-token
            // claim — so the profile keys by email (and converges with Google) even when
            // Firebase's response omits it. Without this, Apple fell back to uid-keying.
            let email = [res.email, appleEmail, FirebaseRTDB.email(fromJWT: idToken)]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            guard let email else {                              // no email anywhere — uid-keyed fallback
                print("[Identity] no email anywhere — uid-keyed fallback")
                profileId = res.uid
                if try await db.get(PlayerIdentity.publicPath(res.uid), as: PlayerIdentity.Profile.self) == nil {
                    try await db.put(PlayerIdentity.publicPath(res.uid), local)
                    dropPending(res.uid)
                }
                synced = true
                Self.persistEmail(nil); markSignedIn()
                print("[Identity] markSignedIn done (uid-keyed) — signedIn=\(signedIn)")
                return
            }
            let key = PlayerIdentity.accountKey(forEmail: email)
            try? await db.claimEmailKey(key, email: email)
            // Throws on a failed read, so a merge never treats an unread account as empty.
            let existing = try await db.get(PlayerIdentity.publicPath(key), as: PlayerIdentity.Profile.self)
            var merged = existing.map { PlayerIdentity.merge(local: local, account: $0) } ?? local
            if PlayerIdentity.isDefaultName(merged.name),
               let n = (appleName ?? res.displayName)?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                merged.name = String(n.prefix(24))              // (A) adopt the provider's name
            }
            profile = merged
            profileId = key
            try await db.put(PlayerIdentity.publicPath(key), merged)
            pending = []; savePending()                         // counted in `merged`
            synced = true
            Self.persistEmail(email)                            // survive Apple's empty token email on relaunch
            markSignedIn()
            print("[Identity] markSignedIn done — signedIn=\(signedIn) profileId=\(profileId ?? "nil")")
            watch(key)                                          // (B) live name sync
            await syncDailyLog(pushLocal: true)                 // (L2) push anon plays, pull the union
        } catch {
            authError = "Sign-in couldn't complete. \((error as NSError).localizedDescription)"
            print("[Identity] Apple sign-in failed: \(error)")
        }
    }

    private func markSignedIn() {
        signedIn = true
        UserDefaults.standard.set(true, forKey: "tidbits.identity.signedIn")
    }

    private static let emailDefaultsKey = "tidbits.identity.email"
    /// Persist the resolved account email so bootstrap can re-key by it after relaunch even
    /// when the (Apple) token omits the email claim. Cleared on sign-out.
    static func persistEmail(_ email: String?) {
        if let email { UserDefaults.standard.set(email, forKey: emailDefaultsKey) }
        else { UserDefaults.standard.removeObject(forKey: emailDefaultsKey) }
    }
    static func persistedEmail() -> String? { UserDefaults.standard.string(forKey: emailDefaultsKey) }

    /// (L2) Daily log sync — when signed in, a daily completion also lands in
    /// dailyLog/{key} so "done today" + the archive follow the identity across devices.
    func syncDailyScore(day: String, score: Int) async {
        guard signedIn, let key = profileId else { return }
        try? await db.put("dailyLog/\(key)/\(day)", score)
    }

    /// Reconcile the local DailyLog with the synced one. On sign-in, push local (anon)
    /// plays first so nothing is lost; then pull the union into the local store.
    func syncDailyLog(pushLocal: Bool = false) async {
        guard signedIn, let key = profileId else { return }
        let remote: [String: Int]
        do { remote = try await db.get("dailyLog/\(key)", as: [String: Int].self) ?? [:] } catch { return }
        // Push only days the account doesn't already have — an established daily score is never
        // overwritten, so replaying a day while logged out can't beat it.
        if pushLocal {
            for (day, score) in DailyLog.all() where remote[day] == nil {
                try? await db.put("dailyLog/\(key)/\(day)", score)
            }
        }
        // The account is authoritative — adopt its value for every day (reconciles cross-device).
        for (day, score) in remote { DailyLog.adopt(day: day, score: score) }
    }

    private var watchTask: Task<Void, Never>?
    /// (B) Live cross-device NAME sync — stream players/{key} and apply remote name changes
    /// (name-only, so a game in progress on another device can't revert local stats). The
    /// SSE stream ends on drop; back off and reconnect. Re-pointed on bootstrap/sign-in/out.
    private func watch(_ key: String) {
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let db = self?.db else { return }
                if let stream = try? await db.stream(PlayerIdentity.publicPath(key)) {
                    do {
                        for try await ev in stream {
                            guard ev.event == "put", ev.path == "/", let data = ev.dataJSON,
                                  let p = try? JSONDecoder().decode(PlayerIdentity.Profile.self, from: data) else { continue }
                            await MainActor.run {
                                guard let self, self.profileId == key, self.profile?.name != p.name else { return }
                                self.profile?.name = p.name
                            }
                        }
                    } catch {}
                }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    /// Sign out → back to a fresh anonymous profile on this device. The account's records
    /// stay in the cloud; signing in again (Apple) restores + merges them.
    func signOut() async {
        EntitlementStore.shared.clearOnSignOut()   // the next person on this device isn't you — never keep cached Club
        do {
            let uid = try await db.signOut()
            profileId = uid
            let fresh = Self.newProfile(name: Self.suggestedName())
            profile = fresh                                     // never the old account's totals
            synced = false
            do {
                if let existing = try await db.get(PlayerIdentity.publicPath(uid), as: PlayerIdentity.Profile.self) {
                    profile = existing
                } else {
                    try await db.put(PlayerIdentity.publicPath(uid), fresh)
                }
                synced = true
            } catch {
                print("[Identity] new profile not read yet: \(error)")
            }
            signedIn = false
            UserDefaults.standard.set(false, forKey: "tidbits.identity.signedIn")
            Self.persistEmail(nil)                              // forget the account email
            watch(uid)                                          // (B) re-point to the fresh anon
        } catch {
            print("[Identity] sign-out failed: \(error)")
        }
    }

    // MARK: - Account deletion (App Store 5.1.1(v))

    /// Permanently delete this player's account and every record keyed to it, then return the
    /// app to a brand-new anonymous identity. Offered on every platform's Settings/Profile
    /// surface — App Review 5.1.1(v) requires an in-app path from "I have an account" to
    /// "it's gone", with no support ticket and no website detour.
    ///
    /// Order matters: the RTDB nodes go first (the auth token dies with the user), the
    /// Identity Toolkit account last. Each node delete is best-effort — a single 403 on a
    /// stale leaderboard row must not strand the caller with a half-deleted account — but the
    /// auth delete is authoritative and its failure IS reported.
    ///
    /// Local state (SwiftData records) is the caller's to wipe; `resetLocalState()` covers the
    /// UserDefaults/Keychain half so the two halves can't drift.
    func deleteAccount() async -> Bool {
        deleteError = nil
        // The check below reads the token, so there has to be one: launched offline, a
        // Google or Apple sign-in read as anonymous and its records were erased.
        do { try await db.ensureAuth() } catch {
            deleteError = "Nothing was deleted. Check your connection and try again."
            return false
        }

        // Firebase refuses to delete an old sign-in, and only after every record was gone.
        if await !db.isAnonymous(), await db.secondsSinceSignIn() ?? .infinity > 300 {
            deleteError = "Nothing was deleted. To confirm it is you, sign out, sign in again, then delete your account."
            return false
        }

        // Without the profile's key, the profile and daily log would outlive the account.
        if profileId == nil { await bootstrap() }
        guard let key = profileId else {
            deleteError = "Nothing was deleted. Check your connection and try again."
            return false
        }
        let authUid = await db.uid

        // Published quizzes are public and carry the name; only this credential can remove them.
        if let authUid {
            var shared = Set<String>()
            for bucket in ["published", "quizzes"] {
                if let data = try? await db.getJSON("playersPrivate/\(authUid)/\(bucket)"),
                   let ids = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    shared.formUnion(ids.keys)
                }
            }
            for id in shared { try? await db.delete("quizzes/\(id)") }
        }

        // 1. Public + account-keyed records.
        try? await db.delete(PlayerIdentity.publicPath(key))
        try? await db.delete("dailyLog/\(key)")
        try? await db.delete("emailOwners/\(key)")
        // 2. Records keyed by the AUTH uid (private bucket, push registry, boards).
        if let authUid {
            try? await db.delete(PlayerIdentity.privatePath(authUid))
            try? await db.delete("pushTokens/\(authUid)")
            for day in DailyLog.all().keys {
                try? await db.delete("dailyBoard/\(day)/\(authUid)")
            }
            let index = await LeaderboardAPI.index()
            for (season, venues) in index {
                for venue in venues {
                    try? await db.delete(PlayerIdentity.standingPath(season: season, venue: venue, uid: authUid))
                }
            }
            // A duel record is SHARED with the opponent — drop only my own slot, never theirs.
            for duel in await DuelStore.shared.mine() {
                try? await db.delete("duels/\(duel.id)/players/\(authUid)")
                try? await db.delete("duelInbox/\(authUid)/\(duel.id)")
            }
        }

        // 3. The credential itself. This is the one that must succeed.
        do {
            let fresh = try await db.deleteAccount()
            watchTask?.cancel(); watchTask = nil
            resetLocalState()
            profileId = fresh
            let profileForDevice = Self.newProfile(name: Self.suggestedName())
            profile = profileForDevice
            try? await db.put(PlayerIdentity.publicPath(fresh), profileForDevice)
            watch(fresh)
            loaded = true
            return true
        } catch {
            deleteError = "Couldn't delete your account. \((error as NSError).localizedDescription)"
            print("[Identity] account deletion failed: \(error)")
            return false
        }
    }

    /// Surfaced to the delete-account UI so a failure is VISIBLE rather than a silent no-op.
    private(set) var deleteError: String?

    /// Set once `seedForScreenshots` runs. Something after the seed was replacing `profile`
    /// again (the macOS Records shot kept reading "0 days" beside 24 games), so once seeded
    /// the store refuses to re-bootstrap over it. Screenshot runs only.
    private var screenshotSeeded = false

    /// The streak the UI should DISPLAY. Normally the profile's, but a screenshot seed pins
    /// it — assigning `profile` kept losing a race with the bootstrap/record write-backs, and
    /// an override nothing else writes is immune to that ordering by construction.
    /// Every Records surface reads this instead of `profile?.streak`.
    private(set) var seededStreak: PlayerIdentity.Streak?
    var displayStreak: PlayerIdentity.Streak { seededStreak ?? profile?.streak ?? .init(current: 0, longest: 0, lastPlayedDay: "", freezes: 0) }

    /// Forget everything this device remembers about the deleted account.
    private func resetLocalState() {
        EntitlementStore.shared.clearOnSignOut()
        signedIn = false
        UserDefaults.standard.set(false, forKey: "tidbits.identity.signedIn")
        Self.persistEmail(nil)
        friends = []
        pending = []; savePending()
        UserDefaults.standard.removeObject(forKey: Self.profileCacheKey)
        UserDefaults.standard.removeObject(forKey: "tidbits.friends")
        UserDefaults.standard.removeObject(forKey: "tidbits.duels")
        DailyLog.clear()
        authError = nil
    }

    /// Screenshot seeding only (`TIDBITS_SEED_RECORDS`): give the local profile a plausible
    /// streak + stats so the Records store shot doesn't read "0 days" next to 24 games.
    /// Local-only — never written to the shared plane.
    func seedForScreenshots(streak: Int, longest: Int, games: Int, correct: Int, answered: Int) {
        screenshotSeeded = true
        seededStreak = .init(current: streak, longest: longest, lastPlayedDay: PlayerIdentity.todayString(), freezes: 1)
        var p = profile ?? Self.newProfile(name: Self.suggestedName())
        p.streak = .init(current: streak, longest: longest, lastPlayedDay: PlayerIdentity.todayString(), freezes: 1)
        p.stats = .init(gamesPlayed: games, questionsAnswered: answered, correct: correct,
                        liveNights: 2, venuesVisited: 1)
        p.rating = .init(value: 1180, games: games, provisional: false)
        #if SHOTS
        p.name = "Sam Rivera"
        friends = [.init(uid: "shots-ana", name: "Ana Whitfield")]
        #endif
        profile = p
    }

    /// Update the public display name.
    func rename(_ name: String) async {
        guard let uid = profileId, profile != nil else { return }
        let t = String(name.trimmingCharacters(in: .whitespaces).prefix(24))
        guard !t.isEmpty else { return }
        do { try await db.patch(PlayerIdentity.publicPath(uid), ["name": t]); profile?.name = t }
        catch { print("[Identity] rename failed: \(error)") }
    }

    /// L4 cosmetics: re-roll the avatar seed → a new deterministic color. Persists + syncs like rename.
    func rerollAvatar() async {
        guard let uid = profileId, profile != nil else { return }
        let seed = String(UUID().uuidString.prefix(8)).lowercased()
        do { try await db.patch(PlayerIdentity.publicPath(uid), ["avatarSeed": seed]); profile?.avatarSeed = seed }
        catch { print("[Identity] avatar reroll failed: \(error)") }
    }

    // MARK: - Social graph (L5): a private "people I've played with" list

    var friends: [PlayerIdentity.Friend] = {
        guard let d = UserDefaults.standard.data(forKey: "tidbits.friends"),
              let list = try? JSONDecoder().decode([PlayerIdentity.Friend].self, from: d) else { return [] }
        return list.sorted { $0.since > $1.since }
    }()

    func isFriend(_ uid: String) -> Bool { friends.contains { $0.uid == uid } }

    private func persistFriends() {
        if let d = try? JSONEncoder().encode(friends) { UserDefaults.standard.set(d, forKey: "tidbits.friends") }
    }

    func addFriend(uid: String, name: String, avatarSeed: String = "") async {
        guard !uid.isEmpty, let me = await db.uid, uid != me, !isFriend(uid) else { return }
        let f = PlayerIdentity.Friend(uid: uid, name: name.isEmpty ? "Player" : name, avatarSeed: avatarSeed,
                                      since: Int(Date().timeIntervalSince1970 * 1000))
        friends.insert(f, at: 0); persistFriends()
        try? await db.put("playersPrivate/\(me)/friends/\(uid)", f)
    }

    func removeFriend(_ uid: String) async {
        friends.removeAll { $0.uid == uid }; persistFriends()
        guard let me = await db.uid else { return }
        try? await db.delete("playersPrivate/\(me)/friends/\(uid)")
    }

    func loadFriends() async {
        guard let me = await db.uid,
              let remote = (try? await db.get("playersPrivate/\(me)/friends", as: [String: PlayerIdentity.Friend].self)) ?? nil
        else { return }
        friends = remote.values.sorted { $0.since > $1.since }; persistFriends()
    }

    // MARK: New profile

    private static func newProfile(name: String) -> PlayerIdentity.Profile {
        PlayerIdentity.Profile(
            name: name,
            createdAt: Int(Date().timeIntervalSince1970 * 1000),
            avatarSeed: String(UUID().uuidString.prefix(8)).lowercased(),
            rating: .init(value: PlayerIdentity.Rating.start, games: 0, provisional: true),
            streak: .init(current: 0, longest: 0, lastPlayedDay: "", freezes: 0),
            stats: .init(gamesPlayed: 0, questionsAnswered: 0, correct: 0, liveNights: 0, venuesVisited: 0))
    }

    private static func suggestedName() -> String {
        #if canImport(GameKit)
        if GameCenterManager.shared.isAuthenticated, !GKLocalPlayer.local.alias.isEmpty {
            return GKLocalPlayer.local.alias
        }
        #endif
        return "Player \(Int.random(in: 1000...9999))"
    }
}

// MARK: - Async friend duels (L5)

nonisolated struct DuelQ: Codable, Sendable {
    var p: String; var o: [String]; var c: Int; var e: String = ""
}
nonisolated struct DuelPlayer: Codable, Sendable {
    var name: String; var done: Bool = false; var score: Int = 0
}
nonisolated struct Duel: Codable, Sendable {
    var createdBy: String; var createdAt: Int; var challenged: String
    var questions: [DuelQ]; var players: [String: DuelPlayer]
}
nonisolated struct DuelInvite: Codable, Sendable, Identifiable {
    var id: String; var from: String; var fromName: String; var at: Int
}
private nonisolated struct DuelInviteWrite: Codable { var from: String; var fromName: String; var at: Int }

/// One row of the duels list — my duel + how it stands (your-turn / waiting / result).
nonisolated struct DuelStanding: Identifiable, Sendable {
    var id: String; var oppName: String; var oppUid: String
    var myDone: Bool; var myScore: Int; var oppDone: Bool; var oppScore: Int
}

/// The async-duel store — mirror of js/duels.js. A duel is one shared question set both players
/// answer on their own time; each writes only their own score slot; the challenger drops an
/// invite in the friend's private inbox. Serverless, $0.
@Observable @MainActor
final class DuelStore {
    static let shared = DuelStore()
    private let db = FirebaseRTDB.shared
    private static let key = "tidbits.duels"

    private(set) var trackedIDs: [String] = UserDefaults.standard.stringArray(forKey: DuelStore.key) ?? []

    private func track(_ id: String) {
        guard !trackedIDs.contains(id) else { return }
        trackedIDs = Array(([id] + trackedIDs).prefix(40))
        UserDefaults.standard.set(trackedIDs, forKey: Self.key)
    }
    private func nowMs() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    func challenge(friendUID: String, friendName: String, questions: [DuelQ]) async -> String? {
        guard let me = await db.uid, !friendUID.isEmpty, !questions.isEmpty else { return nil }
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased())
        let myName = PlayerIdentityStore.shared.profile?.name ?? "You"
        let duel = Duel(createdBy: me, createdAt: nowMs(), challenged: friendUID,
                        questions: questions, players: [me: DuelPlayer(name: myName)])
        do {
            try await db.put("duels/\(id)", duel)
            try await db.put("duelInbox/\(friendUID)/\(id)", DuelInviteWrite(from: me, fromName: myName, at: nowMs()))
            track(id); return id
        } catch { return nil }
    }

    func load(_ id: String) async -> Duel? { (try? await db.get("duels/\(id)", as: Duel.self)) ?? nil }

    func submit(_ id: String, score: Int) async {
        guard let me = await db.uid else { return }
        let myName = PlayerIdentityStore.shared.profile?.name ?? "You"
        try? await db.put("duels/\(id)/players/\(me)", DuelPlayer(name: myName, done: true, score: score))
        track(id)
    }

    func inbox() async -> [DuelInvite] {
        #if SHOTS
        return ShotsData.duelInbox
        #endif
        guard let me = await db.uid,
              let raw = (try? await db.get("duelInbox/\(me)", as: [String: DuelInviteWrite].self)) ?? nil
        else { return [] }
        return raw.map { DuelInvite(id: $0.key, from: $0.value.from, fromName: $0.value.fromName, at: $0.value.at) }
            .sorted { $0.at > $1.at }
    }

    func accept(_ id: String) async {
        track(id)
        if let me = await db.uid { try? await db.delete("duelInbox/\(me)/\(id)") }
    }

    func mine() async -> [DuelStanding] {
        #if SHOTS
        return ShotsData.duels
        #endif
        guard let me = await db.uid else { return [] }
        var out: [DuelStanding] = []
        for id in trackedIDs {
            guard let d = await load(id) else { continue }
            let mine = d.players[me]
            let oppUID = d.players.keys.first { $0 != me } ?? d.challenged
            let opp = d.players[oppUID]
            out.append(DuelStanding(id: id, oppName: opp?.name ?? "Opponent", oppUid: oppUID,
                                    myDone: mine?.done ?? false, myScore: mine?.score ?? 0,
                                    oppDone: opp?.done ?? false, oppScore: opp?.score ?? 0))
        }
        return out
    }
}
