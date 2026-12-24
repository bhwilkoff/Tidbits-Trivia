import Foundation

/// A player joining a Mac-hosted Tidbits Live event (the LiveRoom contract over
/// Firebase RTDB). Shared by the iOS and tvOS join surfaces — same verb, native
/// idiom on top. The web twin is js/live.js; Android is FirebaseNet.kt.
///
/// The player owns `teams/{uid}` + `answers/{qid}/{uid}`; it streams the host's
/// `pub` (current question), `meta` (lifecycle), and its own `scores/{uid}`.
@MainActor
@Observable
final class LivePlayerClient {
    private let db = FirebaseRTDB.shared

    private(set) var code = ""
    private(set) var joined = false
    private(set) var joining = false
    private(set) var pub: LiveRoom.Pub?
    private(set) var meta: LiveRoom.Meta?
    private(set) var score = 0
    var wager = 0   // Wave A: the player's stake for a wager question (UI-bound; clamped to score on send)
    /// A2.14: the round this table's joker is on (0-based), or nil. Read back on join so
    /// a reload keeps the pick; the host locks it when that round starts.
    private(set) var jokerRound: Int?
    var blurred = false   // Wave C: set true if the player left the app during this question (attached to the answer)
    private(set) var submittedQid: String?
    private(set) var chosen: Int?
    private(set) var errorText: String?
    /// The wrap recap: one entry per revealed question, nailed decided by the score.
    private(set) var recap = LiveRecapBook()
    /// How far this device's clock is behind the host's, in ms (tick 33).
    private(set) var hostOffsetMS: Double = 0
    /// The night ended — STICKY. The host tears the room down when it closes the
    /// cockpit, and a joiner that only checked `meta`/`pub` fell back to "Waiting
    /// for the host to start…" and lost its wrap seconds after reading it.
    private(set) var ended = false

    // Live→profile bridge: tally MCQ accuracy across the night, then feed the portable
    // profile once when the game ends (a live night keeps your streak + counts).
    private var liveAnswered = 0
    private var liveCorrect = 0
    private var talliedQid: String?
    private var recordedEnd = false
    private var uid: String?
    private var tasks: [Task<Void, Never>] = []

    /// The player has locked an answer for the current question.
    var hasAnswered: Bool { pub != nil && submittedQid == pub?.qid }

    func join(code rawCode: String, team rawTeam: String) async {
        let code = rawCode.uppercased().filter { $0.isLetter || $0.isNumber }
        let team = rawTeam.trimmingCharacters(in: .whitespaces)
        guard code.count >= 4 else { errorText = "Enter the 4-letter code from the screen."; return }
        guard !team.isEmpty else { errorText = "Enter a team name."; return }
        joining = true; errorText = nil
        do {
            let uid = try await db.ensureAuth()
            self.uid = uid
            let t = LiveRoom.Team(name: team, joinedAt: Self.nowMS())
            try await db.putJSON("\(LiveRoom.path(code))/teams/\(uid)", try JSONEncoder().encode(t))
            self.code = code; self.joined = true; self.joining = false
            jokerRound = (try? await db.get("\(LiveRoom.path(code))/jokers/\(uid)", as: LiveRoom.Joker.self))?.round   // A2.14
            if let r = DebugHooks.liveJoker { await playJoker(r) }   // A2.14 harness: the pick, from the launch
            liveAnswered = 0; liveCorrect = 0; talliedQid = nil; recordedEnd = false
            Self.remember(code: code, team: team)   // easy one-tap rejoin after a restart
            watch(code, uid: uid)
        } catch {
            joining = false
            errorText = "Couldn't join. Check the code and your connection."
        }
    }

    /// G1: buzz in. The payload is EMPTY on purpose — on a buzz round the answer is
    /// spoken out loud to the room, so all the wire carries is who got here first,
    /// and `send` stamps that with the SERVER clock. Mirrors C# `SubmitBuzz`.
    func submitBuzz() async { await send(LiveRoom.Answer(ts: Self.nowMS())) }

    func submit(choice: Int) async { chosen = choice; await send(LiveRoom.Answer(choice: choice, ts: Self.nowMS())) }
    func submit(number: Double) async { await send(LiveRoom.Answer(number: number, ts: Self.nowMS())) }
    func submit(text: String) async { await send(LiveRoom.Answer(text: text, ts: Self.nowMS())) }
    func submit(order: [Int]) async { await send(LiveRoom.Answer(order: order, ts: Self.nowMS())) }
    func submit(pairs: [Int]) async { await send(LiveRoom.Answer(pairs: pairs, ts: Self.nowMS())) }
    func submit(list: [String]) async { await send(LiveRoom.Answer(list: list, ts: Self.nowMS())) }

    /// Write a submission for the current question (any shape) — first-write wins;
    /// the host auto-scores it on reveal from its local Question.
    /// Encode the answer and add `sv` as the RTDB SERVER timestamp, so the host
    /// orders submissions by when they ARRIVED at one clock rather than by what
    /// each player's handset believes the time is.
    static func withServerTimestamp(_ ans: LiveRoom.Answer) throws -> Data {
        let data = try JSONEncoder().encode(ans)
        guard var obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return data }
        obj["sv"] = [".sv": "timestamp"]
        return try JSONSerialization.data(withJSONObject: obj)
    }

    /// A2.14: play (or move) the joker — the round this table doubles. The host only
    /// honours a pick for a round that has not started, so the phone only offers those.
    func playJoker(_ round: Int) async {
        guard let uid, !code.isEmpty else { return }
        let before = jokerRound
        jokerRound = round
        do { try await db.putJSON("\(LiveRoom.path(code))/jokers/\(uid)",
                                  try JSONEncoder().encode(LiveRoom.Joker(round: round, ts: Int(Date().timeIntervalSince1970 * 1000)))) }
        catch { jokerRound = before; errorText = "Joker didn't send — try again." }
    }

    private func send(_ ans: LiveRoom.Answer) async {
        guard let pub, pub.phase == LiveRoom.Phase.question, submittedQid != pub.qid, let uid else { return }
        submittedQid = pub.qid
        errorText = nil
        var ans = ans
        if pub.wager == true { ans.wager = max(0, min(wager, score)) }   // Wave A: attach the stake
        if blurred { ans.blurred = true }   // Wave C: flag if they left the app during this question
        do { try await db.putJSON("\(LiveRoom.path(code))/answers/\(pub.qid)/\(uid)",
                                  try Self.withServerTimestamp(ans)) }
        catch { chosen = nil; submittedQid = nil; errorText = "Answer didn't send — tap again." }
    }

    func leave() async {
        tasks.forEach { $0.cancel() }; tasks = []
        if joined, let uid { try? await db.delete("\(LiveRoom.path(code))/teams/\(uid)") }
        joined = false; pub = nil; meta = nil; score = 0; code = ""; submittedQid = nil; chosen = nil; recap = LiveRecapBook(); ended = false; recordedEnd = false
    }

    private func watch(_ code: String, uid: String) {
        tasks.append(streamTask("\(LiveRoom.path(code))/pub") { [weak self] ev in self?.applyPub(ev) })
        tasks.append(streamTask("\(LiveRoom.path(code))/meta") { [weak self] ev in self?.applyMeta(ev) })
        tasks.append(streamTask("\(LiveRoom.path(code))/scores/\(uid)") { [weak self] ev in self?.applyScore(ev) })
    }
    /// A self-reconnecting SSE subscription. If the connection drops (lock,
    /// background, signal loss, token expiry) the stream ends; we back off briefly
    /// and re-open. RTDB re-sends the whole node on re-subscribe, so the player
    /// transparently resyncs to the current question + score — no manual rejoin for
    /// a transient drop. (The Firebase SDK does this natively on Android/web; the
    /// hand-rolled Apple REST client must do it here.)
    private func streamTask(_ path: String, _ apply: @escaping @MainActor (FirebaseRTDB.StreamEvent) -> Void) -> Task<Void, Never> {
        Task { [db] in
            while !Task.isCancelled {
                if let stream = try? await db.stream(path) {
                    do { for try await ev in stream { await MainActor.run { apply(ev) } } } catch {}
                }
                if !Task.isCancelled { try? await Task.sleep(for: .seconds(1.5)) }
            }
        }
    }

    private func applyPub(_ ev: FirebaseRTDB.StreamEvent) {
        guard let d = ev.dataJSON, let p = try? JSONDecoder().decode(LiveRoom.Pub.self, from: d) else { pub = nil; return }
        if p.qid != pub?.qid { submittedQid = nil; chosen = nil; blurred = false }   // Wave C: reset the focus flag for the new question
        // Tick 33: speak in the HOST's clock. Every deadline on the wire is absolute, so a
        // device whose clock is off counts down to the wrong moment (a bench box 101 s
        // behind showed a 10-minute break as 12).
        hostOffsetMS = LiveClock.offsetMS(pubNow: p.now)
        pub = p
        recap.observe(p, score: score)
        // Tally MCQ accuracy once per question, at reveal (answerIndex is present then).
        if p.phase == LiveRoom.Phase.reveal, talliedQid != p.qid {
            talliedQid = p.qid
            if p.options != nil, submittedQid == p.qid {   // an MCQ we answered
                liveAnswered += 1
                if chosen == p.answerIndex { liveCorrect += 1 }
            }
        }
        recordIfEnded()
    }
    private func applyMeta(_ ev: FirebaseRTDB.StreamEvent) {
        // The host writes `meta/state` ALONE when the night ends ("live" → "ended"),
        // which the stream delivers as a put at path "/state" with a bare string —
        // not a Meta object. Decoding only whole objects meant an Apple joiner of a
        // night whose host never published an `ended` pub (the Mac cockpit) sat on
        // the last reveal forever and never saw its wrap.
        if ev.path == "/state", var m = meta {
            if let d = ev.dataJSON, let state = try? JSONDecoder().decode(String.self, from: d) { m.state = state; meta = m }
            recordIfEnded()
            return
        }
        if let d = ev.dataJSON, let m = try? JSONDecoder().decode(LiveRoom.Meta.self, from: d) {
            // F-010: a host restart on the same code is a NEW session whose
            // positional qids collide with the old one — qid-keyed submission
            // state would lock this player out of a question they never
            // answered. createdAt is the session identity.
            if let old = meta, old.createdAt != m.createdAt {
                submittedQid = nil; chosen = nil; blurred = false
            }
            meta = m
        }
        recordIfEnded()
    }

    /// Feed the portable profile ONCE when the night ends — a live night keeps the
    /// cross-context streak + counts, and MCQ accuracy nudges the rating.
    private func recordIfEnded() {
        guard joined, !recordedEnd, meta?.state == "ended" || pub?.phase == LiveRoom.Phase.ended else { return }
        recordedEnd = true
        ended = true
        recap.finish(score: score)
        let correct = liveCorrect, answered = liveAnswered
        let venue = meta?.venue ?? "", nightScore = score
        Task {
            await PlayerIdentityStore.shared.recordLiveGame(correct: correct, answered: answered)
            await PlayerIdentityStore.shared.recordStanding(venue: venue, score: nightScore)   // Wave E: per-venue season standing
            await captureCoplayers()   // L5 social graph
        }
    }

    /// G7: the teams already in this room, so a player can JOIN one instead of
    /// silently starting a second team with the same name.
    ///
    /// No new wire path: the client already reads `teams` at night-end for the
    /// co-player list, so joining a named team was only ever a question of asking
    /// earlier and showing the answer.
    func existingTeams(code roomCode: String) async -> [RosterTeam] {
        guard let teams = (try? await db.get("\(LiveRoom.path(roomCode))/teams",
                                             as: [String: LiveRoom.Team].self)) ?? nil
        else { return [] }
        let members = teams.map { LiveMember(uid: $0.key, teamName: $0.value.name, joinedAt: $0.value.joinedAt) }
        return LiveTeamRoster.teams(members)
    }

    /// L5 social graph: the co-players from this room, captured at night-end for the "Add" surface.
    private(set) var coplayers: [PlayerIdentity.Friend] = []

    private func captureCoplayers() async {
        guard let me = uid,
              let teams = (try? await db.get("\(LiveRoom.path(code))/teams", as: [String: LiveRoom.Team].self)) ?? nil
        else { return }
        coplayers = teams.compactMap { entry in
            entry.key == me ? nil : PlayerIdentity.Friend(uid: entry.key, name: entry.value.name)
        }
    }
    private func applyScore(_ ev: FirebaseRTDB.StreamEvent) {
        if let d = ev.dataJSON, let v = try? JSONDecoder().decode(Int.self, from: d) { score = v }
        else if !recordedEnd { score = 0 }   // the host deleting the room at the end is not a zero on the wrap
        if recordedEnd { recap.finish(score: score) }   // a late score write at the wrap still settles the last question
    }

    static func nowMS() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    // MARK: Rejoin memory — pre-fill the last game so reconnecting after an app
    // restart is one tap (the anon uid persists, so the team's score is intact).
    private static let codeKey = "tidbits.live.lastCode"
    private static let teamKey = "tidbits.live.lastTeam"
    static var lastCode: String { UserDefaults.standard.string(forKey: codeKey) ?? "" }
    static var lastTeam: String { UserDefaults.standard.string(forKey: teamKey) ?? "" }
    static func remember(code: String, team: String) {
        UserDefaults.standard.set(code, forKey: codeKey)
        UserDefaults.standard.set(team, forKey: teamKey)
    }
}
