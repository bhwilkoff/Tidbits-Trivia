#if os(macOS)
import SwiftUI
import AVFoundation
import CoreAudio
import UniformTypeIdentifiers

// MARK: - Host session (macOS-DESIGN Part A §A3 — the emcee cockpit)

/// The live hosting session: the host drives pacing + reveal, and OWNS the
/// score (manual override is first-class — the #1 gap across the field, §A3.2).
/// v1 is paper-style (teams answer on paper, host marks); networked phone join
/// (#10) layers on top without changing this model.
@Observable
@MainActor
final class LiveHostSession {
    /// The session owns its OWN copy of the night, so this is var: G5 marks board
    /// cells taken as they are played, and the grid the projector draws has to be
    /// the same object the host picks from or the two drift apart mid-round.
    var event: LiveEvent
    var teams: [LiveTeam] = []
    var index = 0
    var revealed = false
    var scoredIndices: Set<Int> = []   // adaptability: score each question ONCE (so go-back / re-reveal never double-scores)
    /// Teams the host accepted by hand on this question (§A3.3): the row says
    /// "Accepted" instead of offering the button again, and "accept from
    /// everyone" never pays one of them twice.
    var manuallyAccepted: Set<String> = []
    /// A3.8: the night's answer sheet, one record per revealed question.
    var answerLog: [LiveAnswerRecord] = []
    /// A3.13: what the last key fix did to the scores; cleared on the next question.
    var rescoreNote: String? = nil
    /// Bumped by the editor's Save when the key changed after reveal; the container re-scores.
    var rescoreRequested = 0
    /// Bumped when the host changes the current question's clip mid-night, so the
    /// container re-offers the media to the phones (Decision 060) — `index` did
    /// not move, and that is what the resync used to key on.
    var mediaEpoch = 0
    var onBreak = false                // adaptability: hold the big screen on an intermission slide (game position preserved)
    /// A3.14: the epoch-ms the host promised to be back, when they set one.
    var breakUntil: Int? = nil
    /// Show the standings SO FAR on the big screen, between rounds. A pub host
    /// reads the scores out after every round; the projector could show a vote
    /// tally per question and the FINAL table, and nothing in between
    /// (COMPETITOR-SCAN G2 — QuizXpress, Sporcle and Crowdpurr all do this).
    var showScores = false
    /// G5: hold the big screen on the pick-a-category GRID, between questions of a
    /// board round. The room cannot pick a cell it cannot see, so this is a real
    /// phase of the round rather than a decoration.
    var showBoard = false
    /// G5: the team whose turn it is to pick (nil = anyone / not a board round).
    var boardChooser: String? = nil
    var finished = false
    var deadlineMs: Int? = nil   // Wave A: epoch-ms countdown deadline for the current timed question
    var locked = false           // Wave C: answers locked ("pencils down") — auto-set at the timer deadline or manually
    var blockedTeams: Set<String> = []   // Wave C: networked team uids the host hid from the big screen (a bad name)
    /// A2.15: the standings in rank order at the LAST between-rounds scoreboard, by
    /// team NAME (a table may be several phones; a paper team has no uid). nil before
    /// the first scoreboard of the night — nothing to have moved from.
    var lastScoreboardRanks: [String]?
    /// A2.15: the round the last scoreboard was taken after, so the slide can say
    /// "since round 2" rather than implying the movement is since the start.
    var lastScoreboardRound = 0

    /// A2.15: the movement shown on the scoreboard that is up now, frozen when it
    /// opened. nil on the first scoreboard of the night (nothing to have moved from)
    /// and whenever no scoreboard is up. Frozen rather than recomputed because scores
    /// do not change while the slide is held, and a chip that flickers is a lie.
    var scoreboardMoves: [String: LiveStandingsMove.Move]?

    /// A2.15: open the between-rounds scoreboard for the round just finished.
    /// `currentRanks` are the team NAMES in rank order right now.
    func openRoundScoreboard(currentRanks: [String], round: Int) {
        scoreboardMoves = lastScoreboardRanks.map { LiveStandingsMove.moves(previous: $0, current: currentRanks) }
        lastScoreboardRanks = currentRanks
        lastScoreboardRound = round
        showScores = true
    }

    /// A2.14: the jokers LOCKED per round (0-based) — team NAMES, because a table may
    /// be several phones. Filled once, when the round's first question goes out.
    var jokersPlayed: [Int: Set<String>] = [:]
    /// A2.14: a paper team's joker, set by the host from the cockpit (the table has no phone).
    var paperJokers: [LiveTeam.ID: Int] = [:]
    var currentRoundIndex: Int { current?.roundIndex ?? 0 }
    /// A2.14: lock the jokers for the round that is starting. Idempotent per round,
    /// so a republish of the first question cannot re-read later picks.
    func lockJokers(picks: [String: Int], teamName: (String) -> String?) {
        guard event.joker == true, current != nil else { return }
        let r = currentRoundIndex
        guard jokersPlayed[r] == nil else { return }
        var played = LiveJoker.played(on: r, picks: picks, teamOf: teamName)
        for (id, pr) in paperJokers where pr == r { if let t = teams.first(where: { $0.id == id }) { played.insert(t.name) } }
        jokersPlayed[r] = played
    }
    func jokerMultiplier(teamName: String) -> Int {
        LiveJoker.multiplier(team: teamName, played: jokersPlayed[currentRoundIndex] ?? [])
    }
    /// A2.14: the round a team's joker is on, locked or still a pick — for the badge.
    func jokerRound(teamName: String, picks: [String: Int], members: [LiveMember]) -> Int? {
        if let r = jokersPlayed.first(where: { $0.value.contains(teamName) })?.key { return r }
        return members.filter { $0.teamName == teamName }.compactMap { picks[$0.uid] }.first
    }
    var jokerRoundsAhead: [LiveRoom.JokerRound] {
        guard event.joker == true, !finished else { return [] }
        return LiveJoker.playable(current: currentRoundIndex, titles: event.rounds.map(\.title),
                                  wager: event.rounds.firstIndex { $0.isWager == true })
    }
    /// G1: teams that already buzzed this question and got it WRONG. They are
    /// skipped when resolving the next buzz, which is what "a wrong buzz reopens
    /// it to the rest" means in practice. Cleared with every question.
    var buzzedOut: Set<String> = []
    func toggleBlocked(_ uid: String) { if blockedTeams.contains(uid) { blockedTeams.remove(uid) } else { blockedTeams.insert(uid) } }
    /// Points DEDUCTED for a wrong answer, 0 = off (the default, and what every
    /// existing night has played under). QuizXpress offers this and pub hosts use
    /// it to stop blind guessing on a four-option question — see COMPETITOR-SCAN
    /// G3. Only a team that ANSWERED can lose points: staying silent is not wrong,
    /// it is declining to guess, and penalising it would punish a table whose phone
    /// died.
    var wrongAnswerPenalty = 0

    /// Points a correct answer is worth this round (host-adjustable; pub default 1).
    var pointsPerCorrect = 1
    /// A2.8: this question's own timer / points when the builder set one.
    var currentQuestionTimer: Int? { currentSlot.flatMap { LiveEvent.override(event.rounds[$0.ri].questionTimers, $0.qi) } }
    var currentQuestionPoints: Int? { currentSlot.flatMap { LiveEvent.override(event.rounds[$0.ri].questionPoints, $0.qi) } }
    /// A2.11: this round's points per correct when the builder set one (a double-points round).
    var currentRoundPoints: Int? { currentSlot.flatMap { event.rounds[$0.ri].points }.flatMap { $0 > 0 ? $0 : nil } }
    /// What a correct answer is worth right now — the question's override, else the round's, else the night's setting.
    var currentPoints: Int { currentQuestionPoints ?? currentRoundPoints ?? pointsPerCorrect }
    /// A2.9: the host's note for THIS question (cockpit only).
    var currentQuestionNote: String? { currentSlot.flatMap { LiveEvent.note(event.rounds[$0.ri].questionNotes, $0.qi) } }
    /// A2.10: this question is a poll — the room votes, nobody scores.
    var currentIsPoll: Bool { currentSlot.map { LiveEvent.isPoll(event.rounds[$0.ri].questionPolls, $0.qi) } ?? false }
    /// Decision 060: the current question's clip as the ROOM is given it (an
    /// https link or a `room:<id>` node reference), set by the host container
    /// once the node is in place; nil until then, and on a question without one.
    var currentMedia: LiveRoom.Media? = nil
    /// What the cockpit says under the Play button about the phones.
    var mediaNote: String? = nil
    /// Epoch ms of the host's Play, published so phones that may autoplay do.
    var mediaStartedAt: Int? = nil
    /// Decision 060 (pictures): the current question's picture node, once it is
    /// in the room; nil until then (the small fallback in `imageURL` shows).
    var currentPicture: LiveRoom.Media? = nil
    /// Per-question display shuffles (fixed once so publish + reveal agree).
    var shuffledOrder: [String] = []
    var shuffledValues: [String] = []

    init(event: LiveEvent) { self.event = event; prepare(); armTimer() }

    /// Compute the display shuffles for the current question (ordering/matching).
    func prepare() {
        shuffledOrder = current?.ordering?.shuffled() ?? []
        shuffledValues = current?.matching?.values.shuffled() ?? []
        buzzedOut = []          // G1: a new question reopens the buzzer to everyone
        currentMedia = nil; mediaNote = nil; mediaStartedAt = nil; currentPicture = nil   // Decision 060: offered when in place
        manuallyAccepted = []
    }

    var questions: [Question] { event.questionStream }
    /// The current question's seat in its round, or nil while the board is up.
    var currentSlot: (ri: Int, qi: Int)? {
        guard let cur = current, let ri = cur.roundIndex, event.rounds.indices.contains(ri) else { return nil }
        let qi = questionInRound.n - 1
        return event.rounds[ri].questions.indices.contains(qi) ? (ri, qi) : nil
    }
    var currentRoundMode: GameMode { currentSlot.map { event.rounds[$0.ri].format } ?? .classic }

    /// The editor's view of the current question, clips named (§A3.6).
    func editorDraft() -> QuestionDraft? {
        guard let slot = currentSlot else { return nil }
        let round = event.rounds[slot.ri]
        var d = QuestionDraft(round.questions[slot.qi])
        d.audioClipName = QuestionDraft.clipName(round.audioBookmarks, slot.qi)
        d.videoClipName = QuestionDraft.clipName(round.videoBookmarks, slot.qi)
        d.hostNote = LiveEvent.note(round.questionNotes, slot.qi) ?? ""
        return d
    }

    /// §A3.6 — a mid-night edit of the question on screen. The night's own copy
    /// changes (so print/export carry the fix), the display shuffles are redone
    /// only when the shuffled content changed (a typo fix must not re-deal an
    /// ordering the room is halfway through), and a clip change re-offers the
    /// media. The caller republishes.
    func replaceCurrent(_ q: Question, audio: QuestionDraft.ClipChange, video: QuestionDraft.ClipChange, note: String? = nil) {
        guard let slot = currentSlot else { return }
        if let note {
            let count = event.rounds[slot.ri].questions.count
            var l = event.rounds[slot.ri].questionNotes ?? []
            while l.count < count { l.append("") }
            l[slot.qi] = note.trimmingCharacters(in: .whitespacesAndNewlines)
            event.rounds[slot.ri].questionNotes = l.contains(where: { !$0.isEmpty }) ? l : nil
        }
        let old = event.rounds[slot.ri].questions[slot.qi]
        event.rounds[slot.ri].questions[slot.qi] = q
        if q.ordering != old.ordering { shuffledOrder = q.ordering?.shuffled() ?? [] }
        if q.matching != old.matching { shuffledValues = q.matching?.values.shuffled() ?? [] }
        let clipsChanged = setClip(audio, video: false, at: slot) || setClip(video, video: true, at: slot)
        if clipsChanged { currentMedia = nil; mediaNote = nil; mediaStartedAt = nil; mediaEpoch += 1 }
    }

    /// The host's ruling that `text` is a correct answer — for the rest of the
    /// night, and for the pack if it is saved: the scorer's own accepted list
    /// grows, so every row that typed it turns ✓ instead of needing a tap each.
    func learnAccepted(_ text: String) {
        guard let slot = currentSlot else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        // Only a typed-answer question has an accepted list to grow; a ruling on a
        // choice question (or a poll) would turn it INTO a typed one.
        guard var acc = event.rounds[slot.ri].questions[slot.qi].accepted else { return }
        guard !GameEngine.matchesAccepted(t, acc) else { return }
        acc.append(t)
        event.rounds[slot.ri].questions[slot.qi].accepted = acc
    }

    /// Put an editor's clip decision onto the round (index-parallel bookmarks,
    /// LIVE-PACKAGE-FORMAT §8.1). Returns whether anything changed.
    @discardableResult
    private func setClip(_ change: QuestionDraft.ClipChange, video: Bool, at slot: (ri: Int, qi: Int)) -> Bool {
        let count = event.rounds[slot.ri].questions.count
        var marks = (video ? event.rounds[slot.ri].videoBookmarks : event.rounds[slot.ri].audioBookmarks) ?? []
        switch change {
        case .keep: return false
        case .remove:
            guard marks.indices.contains(slot.qi), !marks[slot.qi].isEmpty else { return false }
            marks[slot.qi] = Data()
        case .set(let id):
            while marks.count < count { marks.append(Data()) }
            guard let url = LiveMediaStore.fileURL(id), let mark = try? LiveClip.bookmark(for: url) else { return false }
            marks[slot.qi] = mark
        }
        let value: [Data]? = marks.contains(where: { !$0.isEmpty }) ? marks : nil
        if video { event.rounds[slot.ri].videoBookmarks = value } else { event.rounds[slot.ri].audioBookmarks = value }
        return true
    }
    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var roundNumber: Int { (current?.roundIndex ?? 0) + 1 }
    /// The round the interim standings are "after": the current one once any of
    /// its questions has been revealed, else the previous one — a wager round
    /// opens on the standings BEFORE its first question (A3.9).
    var scoredRoundNumber: Int {
        (revealed || questionInRound.n > 1 || scoredIndices.contains(index)) ? roundNumber : max(0, roundNumber - 1)
    }
    var roundCount: Int { max(event.rounds.count, 1) }
    var roundTitle: String {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? event.rounds[ri].title : ""
    }
    /// Wave A: the host's prep note for the current round (cockpit-only; never published).
    var currentRoundNote: String? {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? event.rounds[ri].hostNote : nil
    }
    /// Wave A: is the current round a wager round (teams stake points)?
    var currentRoundIsWager: Bool {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? (event.rounds[ri].isWager ?? false) : false
    }
    /// G4: the first-letter theme of the current round, if it has one — the room
    /// is told the rule on the big screen, not just by the host saying it once.
    var currentRoundLetter: Character? {
        let ri = current?.roundIndex ?? 0
        guard event.rounds.indices.contains(ri) else { return nil }
        return event.rounds[ri].letter?.first.map { Character($0.uppercased()) }
    }
    /// G5: the pick-your-category grid of the current round, if it is a board
    /// round — what the projector draws and the host picks from.
    var currentRoundBoard: LiveBoard? {
        let ri = current?.roundIndex ?? 0
        guard event.rounds.indices.contains(ri) else { return nil }
        return event.rounds[ri].board
    }
    /// Wave B: is the current round a speed round (fastest-first bonus)?
    var currentRoundIsSpeed: Bool {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? (event.rounds[ri].isSpeed ?? false) : false
    }
    /// G1: is the current round a BUZZ round?
    var currentRoundIsBuzz: Bool {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? (event.rounds[ri].isBuzz ?? false) : false
    }


    /// Wave B: the audio clip bookmark for the current question (nil unless it's an audio round).
    var currentAudioBookmark: Data? {
        let ri = current?.roundIndex ?? 0
        guard event.rounds.indices.contains(ri), let bms = event.rounds[ri].audioBookmarks else { return nil }
        let pos = questionInRound.n - 1
        return bms.indices.contains(pos) ? bms[pos] : nil
    }
    /// Wave B: the video clip bookmark for the current question (nil unless it's a video round).
    var currentVideoBookmark: Data? {
        let ri = current?.roundIndex ?? 0
        guard event.rounds.indices.contains(ri), let bms = event.rounds[ri].videoBookmarks else { return nil }
        let pos = questionInRound.n - 1
        return bms.indices.contains(pos) ? bms[pos] : nil
    }
    var questionInRound: (n: Int, of: Int) {
        let ri = current?.roundIndex ?? 0
        let inRound = questions.enumerated().filter { $0.element.roundIndex == ri }
        let pos = (inRound.firstIndex { $0.offset == index } ?? 0) + 1
        return (pos, inRound.count)
    }

    func addTeam(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !teams.contains(where: { $0.name.caseInsensitiveCompare(n) == .orderedSame }) else { return }
        teams.append(LiveTeam(name: n))
    }
    func removeTeam(_ id: LiveTeam.ID) { teams.removeAll { $0.id == id } }
    /// Wave C: merge one team's score into another and drop it (a split team reconciled).
    func merge(_ from: LiveTeam.ID, into to: LiveTeam.ID) {
        guard from != to,
              let fi = teams.firstIndex(where: { $0.id == from }),
              let ti = teams.firstIndex(where: { $0.id == to }) else { return }
        teams[ti].score += teams[fi].score
        teams.remove(at: fi)
    }
    /// Manual score adjustment — the referee model (§A3.2). Never below 0.
    func adjust(_ id: LiveTeam.ID, by delta: Int) {
        guard let i = teams.firstIndex(where: { $0.id == id }) else { return }
        // A2.14: a paper table's joker doubles the host's mark in its joker round.
        let m = paperJokers[id] == currentRoundIndex ? 2 : 1
        teams[i].score = max(0, teams[i].score + delta * m)
    }
    func reveal() { revealed = true; deadlineMs = nil }
    func next() {
        revealed = false
        rescoreNote = nil
        locked = false   // Wave C: new question — answers reopen
        if index + 1 >= questions.count { finished = true } else { index += 1; prepare(); armTimer() }
        // A3.9 (punch list 11): a wager round opens on the STANDINGS — a table stakes
        // knowing where it stands. The host hides them when the tables are ready.
        if !finished, currentRoundIsWager, questionInRound.n == 1 { showScores = true }
        LiveVideoPlayer.shared.stop()   // Wave B: clear the previous question's video + clip (the music bed keeps looping)
        LiveAudioPlayer.shared.stop()
    }

    /// G5: the room picked a cell — play it.
    ///
    /// Marks the cell taken on the ROUND (so the grid the projector draws and the
    /// question the host reads can never disagree) and jumps to that question.
    /// Returns false when the cell is missing or already taken, which is what a
    /// second click on the same tile is; the caller must not advance on that.
    @discardableResult
    func pickBoardCell(_ categoryID: String, _ tier: Int) -> Bool {
        let ri = current?.roundIndex ?? 0
        guard event.rounds.indices.contains(ri),
              var board = event.rounds[ri].board,
              let cell = board.cell(categoryID, tier), !cell.taken,
              board.take(categoryID, tier) else { return false }
        event.rounds[ri].board = board
        guard let target = questions.firstIndex(where: { $0.id == cell.questionID }) else { return false }
        revealed = false
        locked = false
        showBoard = false
        index = target
        prepare()
        armTimer()
        return true
    }

    /// G5: back to the grid for the next pick.
    func returnToBoard() {
        revealed = false
        showBoard = true
    }

    /// G5: the chooser for the next pick, from the team that just answered
    /// correctly. Rotates when nobody did, so one table cannot drive the board.
    func advanceBoardChooser(correct: String?, teams: [String]) {
        boardChooser = LiveBoardBuilder.nextChooser(current: boardChooser, correct: correct, teams: teams)
    }

    /// Adaptability: skip the current question WITHOUT revealing or scoring it ("let's skip this one").
    func skip() {
        guard index + 1 < questions.count else { finished = true; return }
        revealed = false; locked = false
        index += 1; prepare(); armTimer()
        LiveVideoPlayer.shared.stop(); LiveAudioPlayer.shared.stop()
    }

    /// Adaptability: step back to the previous question, shown already-revealed (it was scored;
    /// the scoredIndices guard means re-revealing never double-scores). "Wait, go back."
    func previous() {
        guard index > 0 else { return }
        index -= 1; prepare()
        locked = false; deadlineMs = nil
        revealed = true
        LiveVideoPlayer.shared.stop(); LiveAudioPlayer.shared.stop()
    }
    var canGoBack: Bool { index > 0 }

    /// Adaptability: jump to any question (or the first of any round) on the fly. Un-revealed +
    /// re-armed; the scoredIndices guard keeps scoring correct if you leap over questions.
    func jump(to i: Int) {
        guard questions.indices.contains(i), i != index else { return }
        revealed = false; locked = false
        index = i; prepare(); armTimer()
        LiveVideoPlayer.shared.stop(); LiveAudioPlayer.shared.stop()
    }
    /// Adaptability: extend the current question's countdown live ("give them 30 more seconds").
    /// Starting from now if no timer was running. Re-opens answers if a passed timer had auto-locked.
    func addTime(_ seconds: Int) {
        let base = max(deadlineMs ?? 0, Int(Date().timeIntervalSince1970 * 1000))
        deadlineMs = base + seconds * 1000
        locked = false
    }
    /// Adaptability: drop the countdown entirely (untimed from here).
    func clearTimer() { deadlineMs = nil }

    /// Wave A: arm the per-question countdown from the current round's timer (0/nil = off).
    func armTimer() {
        let ri = current?.roundIndex ?? 0
        let secs = currentQuestionTimer ?? (event.rounds.indices.contains(ri) ? event.rounds[ri].timerSeconds : nil) ?? 0
        deadlineMs = secs > 0 ? Int(Date().timeIntervalSince1970 * 1000) + secs * 1000 : nil
    }
    var standings: [LiveTeam] { teams.sorted { $0.score > $1.score } }

    // MARK: Tie-break engine (§A3.5 — the field punts this; we ship it)

    /// Groups of teams sharing a score (the ties a host must resolve for prizes).
    var tiedGroups: [[LiveTeam]] {
        Dictionary(grouping: teams.filter { $0.score > 0 }, by: \.score)
            .values.filter { $0.count > 1 }
            .sorted { ($0.first?.score ?? 0) > ($1.first?.score ?? 0) }
            .map { $0.sorted { $0.name < $1.name } }
    }
    /// Resolve a tie: the closest guess to `target` wins the tie-break (+1),
    /// nudging them clear. Numeric "closest wins" is the pub-standard protocol.
    func breakTie(target: Double, guesses: [LiveTeam.ID: Double]) {
        guard let winner = guesses.min(by: { abs($0.value - target) < abs($1.value - target) })?.key else { return }
        adjust(winner, by: 1)
    }

    // MARK: Networked publish (the pub state phones/web render — LiveRoom.Pub)

    var currentFormat: String {
        let ri = current?.roundIndex ?? 0
        return event.rounds.indices.contains(ri) ? event.rounds[ri].format.rawValue : ""
    }
    /// The live state to publish for the current question (or an "ended" frame).
    func currentPub() -> LiveRoom.Pub {
        // G5: while the grid is up there is NO live question. Publishing the
        // previous one left it on every phone with its answer buttons live, so the
        // room could answer a question that was no longer being asked.
        if showBoard, let b = currentRoundBoard {
            return LiveRoom.Pub(
                round: roundNumber, roundTitle: roundTitle, qid: "board-\(roundNumber)",
                qNum: 0, qTotal: 0, phase: LiveRoom.Phase.board,
                prompt: "Pick a category", options: nil, format: "", answerIndex: nil,
                board: LiveRoom.BoardPub(
                    categories: b.categories.map { TriviaCategory.named($0).name },
                    tiers: b.tiers,
                    taken: b.cells.filter(\.taken).compactMap { cell in
                        b.categories.firstIndex(of: cell.categoryID).map { "\($0):\(cell.tier)" }
                    },
                    chooser: boardChooser,
                    remaining: b.remaining.count,
                    points: b.pointsRemaining))
        }
        // A finished night publishes an ENDED frame, the way the Apple night host
        // does. It used to republish the last reveal, so a joiner's wrap hung on
        // `meta.state` alone.
        guard let q = current, !finished else {
            return LiveRoom.Pub(round: roundNumber, roundTitle: roundTitle, qid: "end", qNum: 0, qTotal: 0,
                                phase: LiveRoom.Phase.ended, prompt: "", options: nil, format: "", answerIndex: nil)
        }
        let inR = questionInRound
        let mcq = LiveNightHost.isMCQ(q)
        var p = LiveRoom.Pub(round: roundNumber, roundTitle: roundTitle,
                             qid: LiveRoom.qid(round: q.roundIndex ?? 0, question: index),
                             qNum: inR.n, qTotal: inR.of,
                             phase: revealed ? LiveRoom.Phase.reveal : LiveRoom.Phase.question,
                             prompt: q.prompt, options: mcq ? q.options : nil, format: currentFormat,
                             answerIndex: (revealed && mcq) ? q.correctIndex : nil)
        p.imageURL = LiveMediaStore.publishablePicture(q.imageURL).fallback   // §5.3: the https twin, or a SMALL data URL
        p.picture = currentPicture                                             // Decision 060: the full picture, once its node is in the room
        if let c = q.closest { p.numeric = LiveRoom.Numeric(min: c.min, max: c.max, step: c.step, unit: c.unit) }
        if q.ordering != nil { p.orderItems = shuffledOrder }
        if let m = q.matching { p.matchKeys = m.keys; p.matchValues = shuffledValues }
        if let e = q.enumerate { p.enumTarget = e.total }
        if !revealed, let d = deadlineMs { p.deadline = d }   // Wave A: the countdown deadline
        if !revealed, locked { p.locked = true }              // Wave C: pencils down — no more answers
        if !revealed, currentRoundIsWager { p.wager = true }  // Wave A: wager round — joiners show a stake input
        if !revealed, currentRoundIsBuzz { p.buzz = true }    // G1: buzz round — joiners show a BUZZ button
        let ahead = jokerRoundsAhead
        if !ahead.isEmpty { p.jokerRounds = ahead }            // A2.14: the tables can still play a joker
        if let l = currentRoundLetter { p.letter = String(l) }   // G4: first-letter round — joiners see the rule
        if var m = currentMedia { m.startedAt = mediaStartedAt; p.media = m }   // Decision 060: the clip, offered to the phones
        if revealed {   // Wave A: the story behind the answer — the learning payoff, only at reveal
            let s = q.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { p.story = s }
            // ...and where it came from. The charter is learning; the wire never said.
            let t = q.sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { p.source = LiveRoom.Source(title: t, url: q.sourceURL?.absoluteString) }
            p.answer = LiveNightHost.answerLine(q)   // the answer as a line, every format — for the wrap
        }
        p.difficulty = q.difficulty
        // A3.14: the room is on a break. Published so every phone says it too — a table
        // that stepped outside should not come back to a stale question and guess.
        if onBreak { p.onBreak = true; p.breakUntil = breakUntil }
        p.now = Int(Date().timeIntervalSince1970 * 1000)   // tick 33: the host's clock, so a skewed device counts down correctly
        p.points = currentIsPoll ? nil : currentPoints   // A2.11: what a correct answer is worth right now
        if currentIsPoll { p.poll = true; p.answerIndex = nil; p.answer = nil }   // A2.10: there is no right answer to reveal
        return p
    }
}

// MARK: - Host container + cockpit

/// §A3.3 "accept from everyone": the ruling joins the question's accepted list
/// (every matching row turns ✓ and stays that way, and a saved pack carries it),
/// and each team the scorer had refused for that answer is paid once. Same
/// team-dedup as the reveal scorer, so a table with two phones is paid once.
@MainActor
func liveAcceptFromEveryone(_ typed: String, _ q: Question, session: LiveHostSession, net: LiveHostNet) async {
    guard q.accepted != nil, !session.currentIsPoll else { return }   // a ruling is for typed answers; a poll pays nobody
    let scorable = LiveTeamRoster.scorableUIDs(members: net.members,
                                               answeredAt: net.answers.mapValues { $0.sv ?? $0.ts })
    let uids = LiveNightHost.typedAlike(typed, answers: net.answers.filter { scorable.contains($0.key) },
                                        accepted: q.accepted ?? [], already: session.manuallyAccepted)
    session.learnAccepted(typed)
    for uid in uids {
        session.manuallyAccepted.insert(uid)
        await net.setScore(uid, (net.scores[uid] ?? 0) + session.currentPoints)
    }
}

struct LiveHostContainer_macOS: View {
    let event: LiveEvent
    /// A2.13: the night this container is picking back up after a crash, if any.
    var resume: LiveNightSnapshot? = nil
    let onClose: () -> Void
    @Environment(LiveHostCoordinator.self) private var coordinator
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var session: LiveHostSession
    @State private var net = LiveHostNet()
    @State private var lockTask: Task<Void, Never>?   // Wave C: auto-lock at the timer deadline

    init(event: LiveEvent, resume: LiveNightSnapshot? = nil, onClose: @escaping () -> Void) {
        self.event = event; self.resume = resume; self.onClose = onClose
        let s = LiveHostSession(event: resume?.event ?? event)
        if let r = resume {   // A2.13: everything the host held that the wire does not
            s.index = r.index
            s.revealed = r.revealed
            s.scoredIndices = Set(r.scoredIndices)
            s.teams = r.paperTeams.map { LiveTeam(name: $0.name, score: $0.score) }
            s.blockedTeams = Set(r.blockedTeams)
            s.pointsPerCorrect = r.pointsPerCorrect
            s.wrongAnswerPenalty = r.wrongAnswerPenalty
            s.answerLog = r.answerLog
            s.jokersPlayed = Dictionary(uniqueKeysWithValues: (r.jokersPlayed ?? [:]).compactMap { k, v in Int(k).map { ($0, Set(v)) } })
            for (name, round) in r.paperJokers ?? [:] { if let t = s.teams.first(where: { $0.name == name }) { s.paperJokers[t.id] = round } }
        }
        _session = State(initialValue: s)
    }
    /// A2.15: the host has just crossed into a NEW round, so the round that ended gets
    /// its scoreboard — the ritual moment of a pub quiz, and the one the host used to
    /// have to remember to press. Same shape as the wager round's hold (A3.9): it stays
    /// up until the host hides it.
    private func openScoreboardIfRoundEnded(from oldIndex: Int) {
        let questions = session.questions
        guard questions.indices.contains(oldIndex), let now = session.current else { return }
        let was = questions[oldIndex].roundIndex ?? 0
        guard let nowRound = now.roundIndex, nowRound > was else { return }
        var ranked: [(name: String, score: Int)] = net.joinedTeams
            .filter { !session.blockedTeams.contains($0.id) }
            .map { (name: $0.name, score: $0.score) }
        ranked += session.teams.map { (name: $0.name, score: $0.score) }
        let names = ranked.sorted { $0.score == $1.score ? $0.name < $1.name : $0.score > $1.score }.map(\.name)
        session.openRoundScoreboard(currentRanks: names, round: was + 1)
    }

    /// A2.14: the round's first question is out — its jokers are locked.
    private func lockJokersIfRoundStart() {
        guard session.questionInRound.n == 1 else { return }
        session.lockJokers(picks: net.jokerPicks, teamName: { net.teams[$0]?.name })
    }
    /// A2.13: write the recoverable snapshot of where this night is.
    private func saveResume() {
        let code = net.code
        guard !code.isEmpty else { return }
        LiveNightResume.shared.save(LiveNightSnapshot(
            code: code, event: session.event, index: session.index, revealed: session.revealed,
            scoredIndices: Array(session.scoredIndices),
            paperTeams: session.teams.map { .init(name: $0.name, score: $0.score) },
            blockedTeams: Array(session.blockedTeams),
            pointsPerCorrect: session.pointsPerCorrect,
            wrongAnswerPenalty: session.wrongAnswerPenalty,
            answerLog: session.answerLog, savedAt: .now,
            jokersPlayed: Dictionary(uniqueKeysWithValues: session.jokersPlayed.map { (String($0.key), Array($0.value).sorted()) }),
            paperJokers: Dictionary(uniqueKeysWithValues: session.paperJokers.compactMap { id, r in
                session.teams.first { $0.id == id }.map { ($0.name, r) } })))
    }

    /// The single way a night ends. Extracted so the close button and the
    /// TIDBITS_LIVE_AUTOCLOSE hook cannot drift apart — an exit path that only
    /// one of them takes is an exit path nothing tests.
    private func endNight() {
        LiveNightResume.shared.clear()   // A2.13: a night that ended properly never offers to resume
        let net = self.net
        Task { await net.close() }
        coordinator.session = nil            // clear the projector
        coordinator.net = nil
        // ...and CLOSE it. Clearing the session only emptied the projector; the
        // window stayed open on its idle splash forever, which is what left
        // stale "The host will start the night shortly" screens behind after
        // every night. The projector exists to show a session, so it goes when
        // the session does.
        dismissWindow(id: "tidbits-bigscreen")
        onClose()
    }

    var body: some View {
        LiveHostView_macOS(session: session, net: net) { endNight() }
        .onAppear {
            coordinator.session = session          // publish to the big screen (§A1.1)
            coordinator.net = net
            openWindow(id: "tidbits-bigscreen")     // pop the projector window
        }
        // TIDBITS_LIVE_AUTOCLOSE=<seconds> → end the night on its own. The close
        // control is an icon-only Button deep in the view tree, so it has no
        // accessibility name and cannot be driven from a harness; without this
        // the projector's teardown was the one part of the fix nothing could
        // prove. No-op unless the variable is set.
        // Warm the picture cache with the whole night, so the projector shows each
        // picture the instant the host advances instead of after the venue Wi-Fi.
        .task { LiveImageLoader.shared.prefetch(event.questionStream.compactMap(\.imageURL)) }
        // Decision 060: encode every clip of the night early, so the phones'
        // copy is ready before the host reaches the question.
        .task { LiveClipPublisher.shared.prewarm(event) }
        .task {
            guard let raw = ProcessInfo.processInfo.environment["TIDBITS_LIVE_AUTOCLOSE"],
                  let secs = Double(raw) else { return }
            try? await Task.sleep(for: .seconds(secs))
            endNight()
        }
        // TIDBITS_LIVE_EDIT=<prompt> (at TIDBITS_LIVE_EDIT_AT s, default 8) — rewrite
        // the question on screen mid-night, the way the cockpit's Edit does (§A3.6).
        // TIDBITS_LIVE_ACCEPT_ALL=<text> (at TIDBITS_LIVE_ACCEPT_AT s, default 30) —
        // reveal if needed, then rule that typed answer correct for everyone
        // (§A3.3). Both route through the SAME calls as the buttons, so the hook
        // cannot reach a state a host cannot (hooks-are-coverage). No-ops in production.
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let text = env["TIDBITS_LIVE_EDIT"], !text.isEmpty else { return }
            try? await Task.sleep(for: .seconds(Double(env["TIDBITS_LIVE_EDIT_AT"] ?? "") ?? 8))
            guard let q = session.current else { return }
            var d = QuestionDraft(q); d.prompt = text
            session.replaceCurrent(d.build(), audio: .keep, video: .keep)
            await net.publish(session.currentPub())
        }
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let text = env["TIDBITS_LIVE_ACCEPT_ALL"], !text.isEmpty else { return }
            try? await Task.sleep(for: .seconds(Double(env["TIDBITS_LIVE_ACCEPT_AT"] ?? "") ?? 30))
            if !session.revealed { session.reveal(); try? await Task.sleep(for: .seconds(3)) }   // let the reveal scorer run
            guard let q = session.current else { return }
            await liveAcceptFromEveryone(text, q, session: session, net: net)
        }
        // TIDBITS_LIVE_FINISH_AT=<secs> — end the night the way the host does (the
        // final standings; the room stays up, `meta.state` = ended). AUTOCLOSE tears
        // the room down; a wrap has to survive both, in that order.
        .task {
            guard let raw = ProcessInfo.processInfo.environment["TIDBITS_LIVE_FINISH_AT"], let secs = Double(raw) else { return }
            try? await Task.sleep(for: .seconds(secs))
            session.finished = true
        }
        // TIDBITS_LIVE_EXPORT_ANSWERS=<path> — write the answer sheet (A3.8) there at
        // TIDBITS_LIVE_ACCEPT_AT + 8 s, i.e. after the harness's reveal, without a panel.
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let path = env["TIDBITS_LIVE_EXPORT_ANSWERS"], !path.isEmpty else { return }
            let at = (Double(env["TIDBITS_LIVE_ACCEPT_AT"] ?? "") ?? 30) + 8
            try? await Task.sleep(for: .seconds(at))
            try? Data(LiveAnswerLog.csv(session.answerLog).utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        }
        // TIDBITS_LIVE_BED=<name in Documents> — start the music bed 1 s in (A9.2);
        // TIDBITS_LIVE_NEXT_AT=<secs> — advance to the next question the way the host
        // does (reveal first if needed), so a wager round's standings hold can be
        // photographed (A3.9). No-ops in production.
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let name = env["TIDBITS_LIVE_BED"], !name.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1))
            let url = name.contains("/") ? URL(fileURLWithPath: name)
                : FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent(name)
            LiveMusicBed.shared.open(url); LiveMusicBed.shared.toggle()
        }
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let raw = env["TIDBITS_LIVE_NEXT_AT"], let secs = Double(raw) else { return }
            try? await Task.sleep(for: .seconds(secs))
            if !session.revealed { session.reveal(); try? await Task.sleep(for: .seconds(2)) }
            session.next()
        }
        .task { if let pin = DebugHooks.hostRemotePIN { _ = net.startRemote(pin: pin) } }   // G6 harness: a known PIN
        // TIDBITS_LIVE_BREAK=<minutes> (at TIDBITS_LIVE_BREAK_AT s, default 15) — hold the
        // show on a break with a promised return, the way the Hold menu does (A3.14).
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let raw = env["TIDBITS_LIVE_BREAK"], let mins = Int(raw) else { return }
            try? await Task.sleep(for: .seconds(Double(env["TIDBITS_LIVE_BREAK_AT"] ?? "") ?? 15))
            session.breakUntil = mins > 0 ? LiveBreak.until(minutes: mins) : nil
            session.onBreak = true
        }
        // TIDBITS_LIVE_FIX_KEY=<answer> (at TIDBITS_LIVE_FIX_AT s, default 25) — reveal if
        // needed, then replace the current question's accepted list with that answer, the
        // way the editor's Save does — which re-scores the room (A3.13).
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let key = env["TIDBITS_LIVE_FIX_KEY"], !key.isEmpty else { return }
            try? await Task.sleep(for: .seconds(Double(env["TIDBITS_LIVE_FIX_AT"] ?? "") ?? 25))
            guard let q = session.current else { return }
            if !session.revealed { session.reveal(); await scoreReveal(); await net.publish(session.currentPub()); try? await Task.sleep(for: .seconds(3)) }
            // The editor's Save changes the answer text AND its aliases; do the same, so the
            // cockpit's answer line and the wire's `answer` agree.
            var opts = q.options; if q.correctIndex < opts.count { opts[q.correctIndex] = key }
            var fixed = Question(id: q.id, prompt: q.prompt, options: opts, correctIndex: q.correctIndex, categoryID: q.categoryID,
                                 difficulty: q.difficulty, explanation: q.explanation, sourceTitle: q.sourceTitle, sourceURL: q.sourceURL, templateID: q.templateID)
            fixed.tags = q.tags; fixed.imageURL = q.imageURL; fixed.closest = q.closest; fixed.ordering = q.ordering
            fixed.matching = q.matching; fixed.enumerate = q.enumerate; fixed.roundIndex = q.roundIndex; fixed.accepted = [key]
            session.replaceCurrent(fixed, audio: .keep, video: .keep)
            await net.publish(session.currentPub())
            if LiveNightHost.keyDiffers(q, fixed) { await rescoreCurrent() }
        }
        // TIDBITS_LIVE_RENAME=<name> (at TIDBITS_LIVE_RENAME_AT s, default 15) — rename the
        // alphabetically first joined team the way the cockpit does (A3.12).
        .task {
            let env = ProcessInfo.processInfo.environment
            guard let name = env["TIDBITS_LIVE_RENAME"], !name.isEmpty else { return }
            try? await Task.sleep(for: .seconds(Double(env["TIDBITS_LIVE_RENAME_AT"] ?? "") ?? 15))
            if let first = net.joined.sorted(by: { $0.name < $1.name }).first { await net.rename(first.id, to: name) }
        }
        // TIDBITS_LIVE_STATE=reveal|break|standings — put the PROJECTOR into one of
        // the states only a host's clicks can reach.
        //
        // The projector is what the room reads, and until the truncation bug it had
        // never been photographed at all. Every one of these states is a separate
        // layout: the reveal adds the answer capsule, the vote tally and the
        // explanation; standings is a different slide entirely; break is a third.
        // The bug that shipped lived in the ONE state nothing could capture, so the
        // remaining ones get hooks before they are trusted (hooks-are-coverage).
        // No-op in production.
        .task {
            guard let want = ProcessInfo.processInfo.environment["TIDBITS_LIVE_STATE"] else { return }
            try? await Task.sleep(for: .seconds(3))   // let the room open and publish
            switch want {
            case "reveal":    session.reveal()
            case "break":     session.onBreak = true
            case "scores":    session.showScores = true
            case "standings": session.finished = true
            case "board":     session.showBoard = true
            // Wave B: start the clip the way the host does. Routed through the
            // SAME two calls as the cockpit's "Play video on the big screen"
            // button, so the hook cannot reach a state a real host cannot.
            case "video":
                if let vid = session.currentVideoBookmark, LiveClip.isPlayable(vid) {
                    LiveVideoPlayer.shared.openBookmark(vid); LiveVideoPlayer.shared.play()
                    session.mediaStartedAt = LiveHostNet.nowMS()
                }
            default: break
            }
        }
        // G6: the phone remote. The net layer decides whether a command is
        // ACCEPTED (PIN, known verb, unseen id); this only says what the verbs
        // MEAN, routed through the same actions the cockpit buttons use so the
        // remote can never reach a path the laptop cannot.
        .task {
            net.onRemoteCommand = { verb in
                Task { @MainActor in
                    switch verb {
                    case "reveal": if !session.revealed { session.reveal(); await scoreReveal() }
                    case "next":   session.next()
                    case "skip":   session.skip()
                    case "scores": session.showScores.toggle()
                    case "board":
                        if session.currentRoundBoard != nil {
                            session.returnToBoard()
                            await net.publish(session.currentPub())
                        }
                    default: break   // Core already refused anything unknown
                    }
                    await net.publish(session.currentPub())
                }
            }
        }
        // Open the networked room and publish the first question.
        .task {
            await net.open(name: event.name, venue: event.venue, code: resume?.code, resuming: resume != nil)
            await net.setState("live")
            await net.publish(session.currentPub())
            lockJokersIfRoundStart()   // A2.14
            saveResume()   // A2.13: from the first question — a crash before any move is still a crash
            if let q = session.current { LivePlayedLog.shared.record([q.id], night: event.name) }   // A2.6: the room heard it
            await syncMedia()
        }
        .onChange(of: session.rescoreRequested) { _, _ in Task { await rescoreCurrent() } }   // A3.13
        // Re-publish whenever the host advances or reveals; auto-score on reveal.
        .onChange(of: session.index) { old, _ in
            if let q = session.current { LivePlayedLog.shared.record([q.id], night: event.name) }
            openScoreboardIfRoundEnded(from: old)   // A2.15: the between-rounds ritual
            lockJokersIfRoundStart()   // A2.14: the picks for this round are final once its first question is out
            Task { await net.publish(session.currentPub()); await syncMedia() }
        }
        .onChange(of: session.onBreak) { _, _ in Task { await net.publish(session.currentPub()) } }   // A3.14
        // A2.13: keep the night recoverable. Written on every move the host makes, so a
        // crash costs at most the question they were on — never the paper teams, the
        // hidden names, the adjustments or the answer sheet.
        .onChange(of: session.index) { _, _ in saveResume() }
        .onChange(of: session.revealed) { _, _ in saveResume() }
        .onChange(of: session.teams) { _, _ in saveResume() }
        .onChange(of: session.blockedTeams) { _, _ in saveResume() }
        .onChange(of: session.mediaEpoch) { _, _ in
            Task { await net.publish(session.currentPub()); await syncMedia() }
        }
        // Decision 060: the host pressed Play — tell the phones when, so the ones
        // allowed to autoplay start from the same beat.
        .onChange(of: session.mediaStartedAt) { _, _ in
            Task { await net.publish(session.currentPub()) }
        }
        .onChange(of: session.revealed) { _, revealed in
            Task {
                await net.publish(session.currentPub())
                if revealed { await scoreReveal() }
            }
        }
        .onChange(of: session.finished) { _, done in
            if done { Task { await net.setState("ended"); await net.publish(session.currentPub()) } }
        }
        // Wave C: answer-lock timer — when a question is armed with a deadline, auto-lock
        // answers ("pencils down") the moment it passes, and republish so phones stop accepting.
        .onChange(of: session.deadlineMs) { _, deadline in
            lockTask?.cancel()
            Task { await net.publish(session.currentPub()) }   // adaptability: extend/clear updates the room's countdown live
            guard let deadline else { return }
            lockTask = Task {
                let ms = deadline - Int(Date().timeIntervalSince1970 * 1000)
                if ms > 0 { try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000) }
                guard !Task.isCancelled, session.deadlineMs == deadline, !session.revealed else { return }
                session.locked = true
                await net.publish(session.currentPub())
            }
        }
    }

    /// Decision 060: offer the current question's clip to the phones. The node is
    /// written BEFORE the `pub` that references it, and a question the host has
    /// already left is never published over.
    private func syncMedia() async {
        await syncPicture()
        let idx = session.index
        let clip: (Data, String)? = session.currentVideoBookmark.map { ($0, "video") }
            ?? session.currentAudioBookmark.map { ($0, "audio") }
        guard let clip, !clip.0.isEmpty else { return }
        let prepared = await LiveClipPublisher.shared.prepare(bookmark: clip.0, kind: clip.1)
        guard session.index == idx else { return }
        session.mediaNote = prepared.note
        guard let media = prepared.media else { return }
        if let id = prepared.id, let node = prepared.node {
            guard await net.publishMedia(id: id, node) else {
                session.mediaNote = "Not on phones — the room refused the clip"
                return
            }
        }
        guard session.index == idx else { return }
        session.currentMedia = media
        await net.publish(session.currentPub())
    }

    /// Decision 060 (pictures): a store-only picture over the data-URL budget is
    /// written to the room once and then referenced from `pub.picture`.
    private func syncPicture() async {
        let idx = session.index
        guard let q = session.current else { return }
        let pic = await Task.detached(priority: .utility) { LiveMediaStore.publishablePicture(q.imageURL) }.value
        guard session.index == idx, let id = pic.id, let node = pic.node, let wire = pic.wire else { return }
        guard await net.publishMedia(id: id, node) else { return }
        guard session.index == idx else { return }
        session.currentPicture = wire
        await net.publish(session.currentPub())
    }

    /// On reveal, auto-score every joined team's submission for EVERY question type
    /// (shared scorer). Free-text answers are alias-matched; the host reviews +
    /// overrides borderline ones in the scoreboard (§A3.3 leniency). Manual ± still
    /// applies on top (§A3.2).
    /// A3.13: the key was wrong and the room was already paid — take back what this
    /// question paid (from the answer sheet), score it again under the fixed key, and
    /// say what changed. The sheet keeps only the corrected record.
    private func rescoreCurrent() async {
        guard let q = session.current else { return }
        let qid = LiveRoom.qid(round: q.roundIndex ?? 0, question: session.index)
        var before: [String: Int] = [:]
        if let i = session.answerLog.lastIndex(where: { $0.qid == qid }) {
            for l in session.answerLog[i].lines { before[l.uid] = l.points }
            session.answerLog.remove(at: i)
        }
        for (uid, pts) in before where pts != 0 { await net.setScore(uid, (net.scores[uid] ?? 0) - pts) }
        session.scoredIndices.remove(session.index)
        session.manuallyAccepted = []   // a hand ruling on the OLD key is not one on the new key
        await scoreReveal()
        var after: [String: Int] = [:]
        if let r = session.answerLog.last, r.qid == qid { for l in r.lines { after[l.uid] = l.points } }
        let changed = Set(before.keys).union(after.keys).filter { (before[$0] ?? 0) != (after[$0] ?? 0) }.count
        session.rescoreNote = changed == 0 ? "Key fixed — nobody's score changed"
                                           : "Key fixed — re-scored, \(changed) \(changed == 1 ? "team" : "teams") changed"
    }

    private func scoreReveal() async {
        guard let q = session.current else { return }
        guard !session.scoredIndices.contains(session.index) else { return }   // adaptability: score each question ONCE
        session.scoredIndices.insert(session.index)
        let poll = session.currentIsPoll   // A2.10: the room voted; nobody is paid
        let wagerRound = session.currentRoundIsWager
        let speedRound = session.currentRoundIsSpeed
        var speedCorrect: [(uid: String, ts: Int, pts: Int, m: Int)] = []
        // G7: exactly one answer per TEAM reaches the scoreboard. Walking the
        // answers per uid is correct while a device IS a team, and awards a table
        // twice the moment two of its phones answer — or penalises it twice under
        // negative marking.
        let scorable = LiveTeamRoster.scorableUIDs(
            members: net.members,
            answeredAt: net.answers.mapValues { $0.sv ?? $0.ts })
        // A3.8: what each team is PAID here goes on the answer sheet. Counted as it
        // is paid — the room echoes a score write back later, so reading the score
        // after the loop said 0 for a team that had just been credited.
        var paid: [String: Int] = [:]
        defer {
            let inR = session.questionInRound
            let lines = net.answers.filter { scorable.contains($0.key) }.map { uid, ans in
                LiveAnswerRecord.Line(uid: uid, team: net.teams[uid]?.name ?? uid,
                                      submitted: LiveAnswerLog.submitted(q, ans),
                                      points: paid[uid] ?? 0)
            }
            session.answerLog.append(LiveAnswerRecord(qid: LiveRoom.qid(round: q.roundIndex ?? 0, question: session.index),
                                                      round: session.roundNumber, number: inR.n, prompt: q.prompt,
                                                      answer: poll ? "(poll)" : LiveNightHost.answerLine(q), lines: lines))
        }
        if poll { return }
        for (uid, ans) in net.answers where scorable.contains(uid) {
            // A2.14: a table's joker round counts double — points, and the penalty too.
            let m = session.jokerMultiplier(teamName: net.teams[uid]?.name ?? "")
            let pts = LiveNightHost.score(q, ans, shuffledOrder: session.shuffledOrder,
                                          shuffledValues: session.shuffledValues, mcqPoints: session.currentPoints) * m
            if wagerRound {
                // Wave A: stake clamped to the team's current score; correct +stake, wrong −stake.
                let current = net.scores[uid] ?? 0
                let stake = max(0, min(ans.wager ?? 0, current))
                guard stake > 0 else { continue }
                paid[uid] = pts > 0 ? stake : -stake
                await net.setScore(uid, pts > 0 ? current + stake : current - stake)
            } else if pts > 0 {
                if speedRound { speedCorrect.append((uid, ans.sv ?? ans.ts, pts, m)) }   // server clock; falls back for older clients
                else { paid[uid] = pts; await net.setScore(uid, (net.scores[uid] ?? 0) + pts) }
            } else if session.wrongAnswerPenalty > 0 {
                // G3: negative marking. This team ANSWERED and got it wrong; a team
                // that submitted nothing never reaches here, which is the whole point.
                paid[uid] = -session.wrongAnswerPenalty * m
                await net.setScore(uid, (net.scores[uid] ?? 0) - session.wrongAnswerPenalty * m)
            }
        }
        // Wave B: speed round — base points + a fastest-first bonus (1st correct +3, 2nd +2, 3rd +1).
        for (rank, c) in speedCorrect.sorted(by: { $0.ts < $1.ts }).enumerated() {
            let total = c.pts + max(0, 3 - rank) * c.m   // pts already carries the joker
            paid[c.uid] = total
            await net.setScore(c.uid, (net.scores[c.uid] ?? 0) + total)
        }
    }
}

struct LiveHostView_macOS: View {
    @Bindable var session: LiveHostSession
    var net: LiveHostNet
    let onClose: () -> Void
    @State private var newTeam = ""
    @State private var showTieBreak = false
    @State private var tieGroup: [LiveTeam] = []
    @State private var editingCurrent: QuestionDraft?
    @State private var renaming: LiveHostNet.Joined?   // A3.12
    @State private var archived = false                // A2.12: this night is kept once
    @State private var renameText = ""
    @State private var confirmEnd = false

    /// A night still running ends for everyone, so ask; a finished one just closes.
    private func requestEnd() {
        if session.finished { onClose() } else { confirmEnd = true }
    }

    var body: some View {
        Group {
            if session.finished { standings }
            else { cockpit }
        }
        // Explicit min so window resizing measures the prompt at a real width. Without
        // it, .contentMinSize proposes ~0 width to the fixedSize prompt Text, which
        // wraps to one glyph per line and reports a runaway min height (~5800px),
        // pinning the window absurdly tall. The projector avoids this the same way.
        // minHeight raised 560 → 680: the cockpit stage (header + join + question + round
        // indicators + answer distribution + timer + action row + the 3 AV bars) needs more than
        // 560pt, so at the old minimum the bottom AV controls clipped. This keeps the window tall
        // enough to show every control without a risky ScrollView restructure of the tuned layout.
        .frame(minWidth: 900, maxWidth: .infinity, minHeight: 680, maxHeight: .infinity)
        .background(Tidbits.Palette.bg)
        .confirmationDialog("End the night?", isPresented: $confirmEnd) {
            Button("End the night", role: .destructive, action: onClose)
            Button("Keep playing", role: .cancel) {}
        } message: { Text("This ends the night for everyone.") }
        // TIDBITS_LIVE_PROJECTOR=1 — open the big screen on launch (A8.11 coverage). The
        // Mac projector could only be photographed OFFLINE before this, with no live room.
        .task { try? await Task.sleep(for: .seconds(3)); openProjectorIfHooked() }
        // §B2.1 — the Show menu. Published only while a night is on, so the whole
        // menu greys out when there is no show (§B2.3).
        .focusedSceneValue(\.liveShow, LiveShowCommands(
            canGoBack: session.canGoBack,
            revealed: session.revealed,
            onBreak: session.onBreak,
            scoresShown: session.showScores,
            reveal: { session.reveal() },
            next: { session.next() },
            previous: { session.previous() },
            lock: { session.locked = true; Task { await net.publish(session.currentPub()) } },
            skip: { session.skip() },
            editQuestion: { editingCurrent = session.editorDraft() },
            addTime: { session.addTime($0) },
            clearTimer: { session.clearTimer() },
            toggleHold: { session.onBreak.toggle() },
            toggleScores: { session.showScores.toggle() },
            openProjector: { openProjector() },
            endNight: { requestEnd() },
            exportResults: { exportResultsCSV() },
            exportAnswers: { exportAnswersCSV() }))
    }

    /// The projector is a singleton `Window`; `openWindow` focuses the existing one.
    @Environment(\.openWindow) private var openProjectorWindow

    /// Decision 060: one line under the Play button saying whether the phones
    /// have this clip too — "On phones too · 1.2 MB", "On phones by link", or
    /// why not. A clip the room cannot hear on its own phones is not a silent
    /// omission; the host is told, and the PA carries it as before.
    @ViewBuilder private var mediaNoteLine: some View {
        if let note = session.mediaNote {
            Label(note, systemImage: note.hasPrefix("On phones") ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func openProjector() { openProjectorWindow(id: "tidbits-bigscreen") }

    /// TIDBITS_LIVE_PROJECTOR=1 — open the big screen on launch (the Windows box has had
    /// this since 3.36). Without it the Mac projector could only be photographed OFFLINE
    /// by the snapshot renderer, which has no room and therefore no joined tables — so
    /// anything that depends on a live room could not be seen at all.
    private func openProjectorIfHooked() {
        guard ProcessInfo.processInfo.environment["TIDBITS_LIVE_PROJECTOR"] == "1" else { return }
        if LiveProjectorWindow.window == nil { openProjector() }
    }

    // MARK: Cockpit

    private var cockpit: some View {
        HStack(spacing: 0) {
            stage
            Divider().overlay(Tidbits.Palette.border)
            scoreboard
        }
    }

    private var stage: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Two rows on purpose. One row held the title, five commands and the
            // round name, so at any real window width something had to shrink —
            // and what shrank was a LABEL, into an ellipsis. Title and state on
            // top, commands beneath, and the command row wraps.
            HStack(spacing: 12) {
                Button(action: requestEnd) { Image(systemName: "xmark") }
                    .buttonStyle(RoundIconButtonStyle()).keyboardShortcut(.cancelAction)
                    .help("End the night and close the projector").accessibilityLabel("End night")
                Text(session.event.name).font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("ROUND \(session.roundNumber)/\(session.roundCount) · \(session.roundTitle)")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.trailing)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(Tidbits.Palette.bgDeep))
                    .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { cockpitCommands }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) { cockpitCommands }
                }
            }
            stageBody
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The cockpit's command row, factored out so `ViewThatFits` can lay it out on
    /// one line or wrap it without either copy truncating.
    @ViewBuilder private var cockpitCommands: some View {
        Group {
                Button { session.showScores.toggle() } label: {   // G2: scores between rounds
                    Label(session.showScores ? "Hide scores" : "Scores",
                          systemImage: "list.number")
                }
                .buttonStyle(CompactButtonStyle(fill: session.showScores ? Tidbits.Palette.blue : Tidbits.Palette.surface,
                                                textColor: session.showScores ? Pop.blue.on : Tidbits.Palette.ink))
                .help("Show the standings so far on the big screen")
                // G6: pair a phone as a remote. The PIN is shown HERE, on the
                // laptop, and nowhere else — the room code is on the projector, so
                // it authorises nothing. Unpaired, the host refuses every command.
                Button {
                    if net.remotePIN.isEmpty { _ = net.startRemote() } else { net.stopRemote() }
                } label: {
                    Label(net.remotePIN.isEmpty ? "Phone remote" : "Remote PIN \(net.remotePIN)",
                          systemImage: "iphone.radiowaves.left.and.right")
                }
                .buttonStyle(CompactButtonStyle(fill: net.remotePIN.isEmpty ? Tidbits.Palette.surface : Tidbits.Palette.blue,
                                                textColor: net.remotePIN.isEmpty ? Tidbits.Palette.ink : Pop.blue.on))
                .help(net.remotePIN.isEmpty
                      ? "Pair your phone to reveal and advance while you walk the room"
                      : "Type this PIN into your phone. Click again to unpair.")
                Menu {   // A3.14: a break with a stated return time is what a host writes on a board
                    ForEach(LiveBreak.choices, id: \.self) { m in
                        Button("Back in \(m) minutes") {
                            session.breakUntil = LiveBreak.until(minutes: m)
                            if !session.onBreak { session.onBreak = true } else { Task { await net.publish(session.currentPub()) } }
                        }
                    }
                    if session.onBreak, session.breakUntil != nil {
                        Divider()
                        Button("No return time") {
                            session.breakUntil = nil
                            Task { await net.publish(session.currentPub()) }
                        }
                    }
                } label: {
                    Label(session.onBreak ? "Resume" : "Hold", systemImage: session.onBreak ? "play.fill" : "pause.fill")
                } primaryAction: {
                    session.onBreak.toggle()
                    if !session.onBreak { session.breakUntil = nil }   // resuming clears the promise
                }
                // Filled only while the break is ACTIVE — the state has to be
                // readable across a room, not inferred from a word.
                .menuStyle(.button)
                .buttonStyle(CompactButtonStyle(fill: session.onBreak ? Tidbits.Palette.mint : Tidbits.Palette.surface))
                .fixedSize()
                .keyboardShortcut("b", modifiers: .command)
                .help(session.onBreak ? "Resume the game" : "Hold — the big screen and every phone say the room is on a break (⌘B); the menu promises a return time")
                .accessibilityIdentifier("live.hold")
                Menu {   // adaptability: jump to any round/question on the fly
                    ForEach(Array(session.event.rounds.enumerated()), id: \.offset) { ri, round in
                        Section(round.title) {
                            ForEach(Array(session.questions.enumerated()).filter { $0.element.roundIndex == ri }, id: \.offset) { pair in
                                Button("\(pair.offset + 1). \(String(pair.element.prompt.prefix(50)))") { session.jump(to: pair.offset) }
                            }
                        }
                    }
                } label: { Label("Jump", systemImage: "list.number") }
                .menuStyle(.button).buttonStyle(CompactButtonStyle()).fixedSize()
                // §A8.7: what the room sees. Each element of the live slide is a
                // check item; the question and its answer are not on the list.
                Menu {
                    ForEach(LiveProjectorElements.all) { e in
                        Toggle(e.title, isOn: Binding(
                            get: { LiveProjectorElements.shared.shows(e.id) },
                            set: { LiveProjectorElements.shared.set(e.id, shown: $0) }))
                    }
                    Divider()
                    Button("Show everything") { LiveProjectorElements.shared.showEverything() }
                        .disabled(LiveProjectorElements.shared.hiddenCount == 0)
                    Divider()
                    ProjectorThemePicker()
                    Divider()
                    // A8.10: the projector goes full screen from here — on the
                    // display the host names, or wherever the window is now.
                    Button(LiveProjectorWindow.isFullScreen ? "Exit full screen" : "Full screen") {
                        if LiveProjectorWindow.window == nil { openProjector() }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { LiveProjectorWindow.toggleFullScreen() }
                    }
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { i, screen in
                        Button("Full screen on \(screen.localizedName)") {
                            if LiveProjectorWindow.window == nil { openProjector() }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { LiveProjectorWindow.fullScreen(on: screen) }
                        }
                    }
                } label: {
                    // Compact: the toolbar is already six controls wide, and a
                    // long label here truncated "Scores" to "Sco…" on a laptop.
                    let n = LiveProjectorElements.shared.hiddenCount
                    Label(n == 0 ? "Screen" : "Screen · \(n) off", systemImage: "tv")
                }
                .menuStyle(.button).buttonStyle(CompactButtonStyle(
                    fill: LiveProjectorElements.shared.hiddenCount == 0
                        ? Tidbits.Palette.surface : Tidbits.Palette.yellow)).fixedSize()
                .help("Choose which elements the projector shows. The question and its answer always show.")
        }
    }

    /// The rest of the cockpit, below the header.
    @ViewBuilder private var stageBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            if net.isOpen {
                HStack(spacing: 8) {
                    if let qr = makeLiveQR(liveJoinURL(net.code)) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 40, height: 40)
                            .padding(3).background(RoundedRectangle(cornerRadius: 4).fill(Tidbits.Palette.qrPlate))
                    }
                    Text("Players scan, or join at tidbitstrivia.com/live").font(.callout).foregroundStyle(Tidbits.Palette.inkSoft)
                    Text("CODE \(net.code)").font(.system(size: 15, weight: .black, design: .monospaced)).foregroundStyle(Tidbits.Palette.ink)
                    if !net.joined.isEmpty {
                        // Phones, not teams: this line tells the host whether the
                        // ROOM is filling up, and a table of three phones is three
                        // people who got in.
                        Text("· \(net.joined.count) joined").font(.callout).foregroundStyle(Tidbits.Palette.mintText)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .chunkyCard(fill: Tidbits.Palette.surface)
            }
            // G5: while the board is up nobody has picked a cell yet, so there IS
            // no current question. Showing the previous one with a live "Reveal
            // answer" under it invites the host to reveal a question the room was
            // never asked — which is what the first version of this panel did.
            if session.showBoard, let board = session.currentRoundBoard {
                boardPicker(board)
            } else if let q = session.current {
                let inR = session.questionInRound
                HStack {
                    Text("Question \(inR.n) of \(inR.of)").font(.callout).foregroundStyle(Tidbits.Palette.inkSoft)
                    Spacer()
                    // §A3.6: a typo the room is reading, fixed without leaving the
                    // night — the edit republishes to every phone and the screen.
                    Button { editingCurrent = session.editorDraft() } label: {
                        Label("Edit question", systemImage: "pencil")
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .keyboardShortcut("e", modifiers: .command)
                    .help("Fix this question for the room — wording, options, answer, clip (⌘E)")
                    .accessibilityIdentifier("live.editQuestion")
                }
                if session.currentQuestionTimer != nil || session.currentQuestionPoints != nil || session.currentRoundPoints != nil {   // A2.8 / A2.11
                    HStack(spacing: 10) {
                        if let t = session.currentQuestionTimer { Label("\(t) s for this one", systemImage: "timer") }
                        if let pts = session.currentQuestionPoints { Label("\(pts) pt\(pts == 1 ? "" : "s") for this one", systemImage: "star.fill") }
                        else if let pts = session.currentRoundPoints { Label("\(pts) pts a question this round", systemImage: "star.fill").accessibilityIdentifier("live.roundPoints") }
                    }
                    .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                }
                Text(q.prompt).font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Tidbits.Palette.ink).fixedSize(horizontal: false, vertical: true)
                if let img = q.imageURL {   // what the room is looking at, so the host can talk to it
                    LiveQuestionImage(url: img)
                        .frame(maxWidth: 360, maxHeight: 180)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let note = session.currentRoundNote, !note.isEmpty {   // Wave A: host prep note (cockpit only)
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "note.text").foregroundStyle(Tidbits.Palette.blue)
                        Text(note).font(.callout).foregroundStyle(Tidbits.Palette.blueText).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Tidbits.Palette.blue.opacity(0.12)))
                }
                if session.currentIsPoll {   // A2.10
                    Label("Poll — the room votes, nobody scores", systemImage: "chart.bar.fill")
                        .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                }
                if let note = session.currentQuestionNote {   // A2.9: the host's cue for THIS question
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "text.bubble").foregroundStyle(Tidbits.Palette.blue)
                        Text(note).font(.callout).foregroundStyle(Tidbits.Palette.blueText).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Tidbits.Palette.blue.opacity(0.12)))
                    .accessibilityIdentifier("live.cockpitQuestionNote")
                }
                if let note = session.rescoreNote {   // A3.13
                    Label(note, systemImage: "arrow.triangle.2.circlepath")
                        .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                        .accessibilityIdentifier("live.rescoreNote")
                }
                if session.currentRoundIsWager {   // Wave A: wager round indicator
                    Label(session.showScores ? "Wager round — the standings are on the big screen so the tables can stake; hide them when they are ready"
                                             : "Wager round — teams stake points (correct +stake, wrong −stake)", systemImage: "dollarsign.circle.fill")
                        .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                }
                if session.currentRoundIsSpeed {   // Wave B: speed round indicator
                    Label("Speed round — fastest correct answers earn a bonus (+3/+2/+1)", systemImage: "bolt.fill")
                        .font(.callout).foregroundStyle(Tidbits.Palette.yellowText)
                }
                // An audio/video round shows either a WORKING play control or an
                // explicit "unavailable" line — never a Play button that does
                // nothing, which is what shipped and is what the host discovers
                // mid-round with a room watching.
                if let clip = session.currentAudioBookmark {   // Wave B: audio round — play this question's clip
                    if LiveClip.isPlayable(clip) {
                        Button {
                            LiveAudioPlayer.shared.openBookmark(clip); LiveAudioPlayer.shared.togglePlay()
                            if LiveAudioPlayer.shared.isPlaying { session.mediaStartedAt = LiveHostNet.nowMS() }   // Decision 060: cue the phones
                        } label: {
                            Label("Play this clip", systemImage: "play.circle.fill").font(.body)
                        }
                        .buttonStyle(.bordered).tint(Tidbits.Palette.accent)
                        mediaNoteLine
                    } else {
                        Label("Clip unavailable — re-attach it in the builder", systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                    }
                }
                if let vid = session.currentVideoBookmark {   // Wave B: video round — play on the big screen
                    if LiveClip.isPlayable(vid) {
                        Button {
                            LiveVideoPlayer.shared.openBookmark(vid); LiveVideoPlayer.shared.play()
                            session.mediaStartedAt = LiveHostNet.nowMS()   // Decision 060: cue the phones
                        } label: {
                            Label("Play video on the big screen", systemImage: "play.rectangle.fill").font(.body)
                        }
                        .buttonStyle(.bordered).tint(Tidbits.Palette.accent)
                        mediaNoteLine
                    } else {
                        Label("Video unavailable — re-attach it in the builder", systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(Tidbits.Palette.coralText)
                    }
                }
                if session.revealed {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Tidbits.Palette.mint)
                        Text(q.correctAnswer).font(.title2.weight(.semibold)).foregroundStyle(Tidbits.Palette.ink)
                    }
                    if !q.explanation.isEmpty {
                        Text(q.explanation).font(.body).foregroundStyle(Tidbits.Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !q.sourceTitle.isEmpty {   // the host can say where it came from — and open it
                        if let u = q.sourceLink {
                            Link(destination: u) { Label("Wikipedia · \(q.sourceTitle)", systemImage: "book.closed").font(.callout) }
                        } else {
                            Label("Wikipedia · \(q.sourceTitle)", systemImage: "book.closed").font(.callout).foregroundStyle(Tidbits.Palette.inkSoft)
                        }
                    }
                } else {
                    Text("Read it out. Reveal the answer when the room is ready.")
                        .font(.callout).foregroundStyle(Tidbits.Palette.inkSoft)
                }
            }
            answerDistribution   // §A3.4: live per-option tally — read the room before revealing
            if !session.revealed, session.current != nil {   // adaptability: extend/clear the countdown live
                HStack(spacing: 8) {
                    Image(systemName: "timer").foregroundStyle(Tidbits.Palette.inkSoft)
                    Button("+30s") { session.addTime(30) }.buttonStyle(CompactButtonStyle())
                    Button("+15s") { session.addTime(15) }.buttonStyle(CompactButtonStyle())
                    if session.deadlineMs != nil {
                        Button("Clear timer") { session.clearTimer() }.buttonStyle(CompactButtonStyle())
                    }
                }
            }
            Spacer()
            HStack(spacing: 12) {
                Button { session.previous() } label: { Image(systemName: "chevron.left") }   // adaptability: go back
                    .buttonStyle(RoundIconButtonStyle(diameter: 38))
                    .disabled(!session.canGoBack)
                    .accessibilityLabel("Previous question")
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                    .help("Back to the previous question (⌘←)")
                if session.showBoard {
                    // G5: the room is choosing. The only move is to pick a cell in
                    // the grid above, or to move on once the board is clear — a
                    // Lock/Skip/Reveal row here acts on a question nobody has asked.
                    if session.currentRoundBoard?.isComplete == true {
                        Button("Board clear — next round") { session.showBoard = false; session.next() }
                            .buttonStyle(TransportButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                            .keyboardShortcut(.defaultAction)
                    } else {
                        Text("Waiting for the room to pick a cell.")
                            .font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
                    }
                } else if !session.revealed {
                    Button(session.locked ? "Answers locked" : "Lock answers") {   // Wave C: manual pencils-down
                        session.locked = true; Task { await net.publish(session.currentPub()) }
                    }
                    .buttonStyle(TransportButtonStyle())
                    .disabled(session.locked)
                    .keyboardShortcut("l", modifiers: .command)
                    .help("Pencils down — stop accepting answers (⌘L)")
                    Button("Skip") { session.skip() }   // adaptability: skip this question (no score)
                        .buttonStyle(TransportButtonStyle())
                        .keyboardShortcut(.rightArrow, modifiers: .command)
                        .help("Skip this question — no score (⌘→)")
                    // G1: the buzz panel. Only on a buzz round, and only once
                    // somebody has actually buzzed — a control that names nobody is
                    // noise in a cockpit the host is driving live.
                    if session.currentRoundIsBuzz, !session.revealed,
                       let uid = LiveNightHost.firstBuzz(net.answers, excluding: session.buzzedOut) {
                        let who = net.teams[uid]?.name ?? "Team"
                        Text("\(who) buzzed").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.coralText)
                        Button("Correct") {
                            Task {
                                await net.setScore(uid, (net.scores[uid] ?? 0) + session.currentPoints)
                                session.reveal()
                            }
                        }
                        .buttonStyle(TransportButtonStyle(fill: Tidbits.Palette.mint))
                        .help("Award \(session.currentPoints) and reveal")
                        Button("Wrong") { session.buzzedOut.insert(uid) }
                            .buttonStyle(TransportButtonStyle())
                            .help("Rule this team out and reopen the buzzer to the rest")
                    }
                    Button("Reveal answer") { session.reveal() }
                        .buttonStyle(TransportButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                        .keyboardShortcut(.defaultAction)
                        .help("Show the answer on the big screen (Space)")
                } else if session.currentRoundBoard != nil {
                    // G5: on a board round the room chooses, so "Next question" is
                    // the wrong verb — the host goes BACK TO THE BOARD and taps
                    // whatever was called out.
                    Button(session.currentRoundBoard?.isComplete == true ? "Board clear — next round" : "Back to the board") {
                        if session.currentRoundBoard?.isComplete == true {
                            session.next()
                        } else {
                            session.returnToBoard()
                            // Republish: the flag alone changes the host's screen and
                            // leaves the last question live on every phone.
                            Task { await net.publish(session.currentPub()) }
                        }
                    }
                    .buttonStyle(TransportButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(session.index + 1 >= session.questions.count ? "Finish night" : "Next question") { session.next() }
                        .buttonStyle(TransportButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                        .keyboardShortcut(.defaultAction)
                        .help("Move the room on (Space)")
                }
                Spacer()
                Text("\(session.index + 1) / \(session.questions.count) overall · Space to advance")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            showBar       // Wave B: stingers + clip playback + music bed, one wrapping row
            Button("") {   // intuitive: SPACE = advance the show (reveal → next) — the emcee's clicker key.
                guard !session.onBreak else { return }   // won't fire while a text field is focused (the field takes space)
                if session.revealed { session.next() } else { session.reveal() }
            }
            .keyboardShortcut(.space, modifiers: [])
            .buttonStyle(.plain).frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// G5 — the cockpit's pick-a-category grid.
    private func boardPicker(_ board: LiveBoard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(session.boardChooser.map { "\($0) picks" } ?? "Pick a category")
                .font(.headline).foregroundStyle(Tidbits.Palette.ink)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    ForEach(board.categories, id: \.self) { c in
                        Text(TriviaCategory.named(c).name)
                            .font(.caption).bold().foregroundStyle(Tidbits.Palette.inkSoft)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                ForEach(board.tiers, id: \.self) { t in
                    GridRow {
                        ForEach(board.categories, id: \.self) { c in
                            if let cell = board.cell(c, t) {
                                Button("\(cell.points)") {
                                    if session.pickBoardCell(c, t) {
                                        Task { await net.publish(session.currentPub()) }
                                    }
                                }
                                    .buttonStyle(.bordered)
                                    .disabled(cell.taken)
                                    .help(cell.taken ? "Already played" : "Play this cell")
                            } else {
                                Text("—").font(.caption).foregroundStyle(Tidbits.Palette.inkSoft)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
            Text("\(board.remaining.count) left · " + pluralized(board.pointsRemaining, "point") + " on the board")
                .font(.caption).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .padding(12).quietCard()
    }

    /// The show controls as ONE wrapping row. They used to render as three
    /// separate left-aligned rows stacked under the transport, which on a real
    /// cockpit reads as a pile of loose buttons rather than a control surface —
    /// and the bottom two ran off the panel the moment the window narrowed.
    /// `Layout`-free: an HStack in a ViewThatFits reflows to two lines instead
    /// of clipping (the Windows §6.3b rule, which is the same trap).
    private var showBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { sfxBar; Divider().frame(height: 20); audioClipBar; Divider().frame(height: 20); musicBedBar }
            VStack(alignment: .leading, spacing: 8) {
                sfxBar
                HStack(spacing: 10) { audioClipBar; Divider().frame(height: 20); musicBedBar }
            }
            // The narrowest cockpit: the output menu takes its own line, so the stingers fit.
            VStack(alignment: .leading, spacing: 8) {
                outputMenu
                stingers
                audioClipBar
                musicBedBar
            }
        }
    }

    /// Wave B: the SFX / stinger board — the host fires show sounds through the Mac's output
    /// (the venue PA when connected). Sounds are synthesized, so nothing is licensed or bundled.
    private var sfxBar: some View {
        HStack(spacing: 8) {
            outputMenu
            Divider().frame(height: 20)
            stingers
        }
    }

    private var outputMenu: some View {
        Menu {   // Wave B: route show audio to the venue PA (or any output device)
            Button("System default") { LiveSFXBoard.shared.select(deviceID: nil, name: "System default") }
            ForEach(LiveSFXBoard.availableOutputs(), id: \.id) { dev in
                Button(dev.name) { LiveSFXBoard.shared.select(deviceID: dev.id, name: dev.name) }
            }
        } label: { Label(LiveSFXBoard.shared.outputName, systemImage: "hifispeaker.fill") }
            .menuStyle(.button).buttonStyle(CompactButtonStyle()).fixedSize()
    }

    private var stingers: some View {
        HStack(spacing: 8) {
            ForEach(LiveSFXBoard.Stinger.allCases) { s in
                Button { LiveSFXBoard.shared.play(s) } label: {
                    Label(s.label, systemImage: s.symbol)
                }
                .buttonStyle(CompactButtonStyle())
                .keyboardShortcut(s.shortcut, modifiers: [])
            }
        }
    }

    /// Wave B: play an audio clip through the routed output (walk-in music, an audio-round clip).
    private var audioClipBar: some View {
        let audio = LiveAudioPlayer.shared
        return HStack(spacing: 10) {
            Button { pickAudioClip() } label: { Label("Open clip…", systemImage: "music.note.list") }
                .buttonStyle(CompactButtonStyle())
            if !audio.trackName.isEmpty {
                Button { audio.togglePlay() } label: { Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill") }
                    .buttonStyle(RoundIconButtonStyle(tint: Tidbits.Palette.mint))
                    .accessibilityLabel(audio.isPlaying ? "Pause clip" : "Play clip")
                Button { audio.stop() } label: { Image(systemName: "stop.fill") }
                    .buttonStyle(RoundIconButtonStyle())
                    .accessibilityLabel("Stop clip")
                Text(audio.trackName).font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).lineLimit(1)
            }
        }
    }

    private func pickAudioClip() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .mp3, .wav, .mpeg4Audio, .aiff]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { LiveAudioPlayer.shared.open(url) }
    }

    /// Wave B: a looping background music bed (walk-in / between-round) with a level slider.
    private var musicBedBar: some View {
        let bed = LiveMusicBed.shared
        return HStack(spacing: 10) {
            Button { pickMusicBed() } label: { Label("Music bed…", systemImage: "music.quarternote.3") }
                .buttonStyle(CompactButtonStyle())
            if bed.ducked {   // A9.2: under a clip
                Text("ducked").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.coralText).accessibilityIdentifier("live.bedDucked")
            }
            if !bed.trackName.isEmpty {
                Button { bed.toggle() } label: { Image(systemName: bed.isPlaying ? "pause.fill" : "play.fill") }
                    .buttonStyle(RoundIconButtonStyle(tint: Tidbits.Palette.blue))
                    .accessibilityLabel(bed.isPlaying ? "Pause music bed" : "Play music bed")
                Image(systemName: "speaker.fill").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                Slider(value: Binding(get: { Double(bed.volume) }, set: { bed.volume = Float($0) }), in: 0...1).frame(width: 90)
                    .accessibilityLabel("Music bed volume")
                Text(bed.trackName).font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).lineLimit(1)
            }
        }
    }

    private func pickMusicBed() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .mp3, .wav, .mpeg4Audio, .aiff]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { LiveMusicBed.shared.open(url) }
    }

    // MARK: Scoreboard (manual scoring — the differentiator)

    private var scoreboard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The title and the scoring rules are TWO rows. Sharing one row inside a
            // 320pt sidebar wrapped the heading to "Team / s" and "No penalty" to
            // three lines — the §5.7 proportion rule, which a bigger font exposed.
            HStack(spacing: 10) {
                Text("Teams").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                    .fixedSize()
                Spacer(minLength: 0)
                Button { exportResultsCSV() } label: { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(RoundIconButtonStyle())
                    .help("Export standings to CSV").accessibilityLabel("Export standings to CSV")
                Menu {
                    Button("Export answer sheet as CSV…") { exportAnswersCSV() }.disabled(session.answerLog.isEmpty)
                } label: { Image(systemName: "list.bullet.rectangle") }
                .menuStyle(.borderlessButton).frame(width: 24)
                .help("Every team's submission and credit, question by question (A3.8)")
            }
            .padding(.horizontal, 12).padding(.top, 12)
            HStack(spacing: 10) {
                Stepper(value: $session.wrongAnswerPenalty, in: 0...5) {
                    Text(session.wrongAnswerPenalty == 0
                         ? "No penalty"
                         : "−\(session.wrongAnswerPenalty) pt\(session.wrongAnswerPenalty == 1 ? "" : "s")/wrong")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                .help("Deduct points for a wrong answer. Teams that do not answer are never penalised.")
                Stepper(value: $session.pointsPerCorrect, in: 1...10) {
                    Text("\(session.pointsPerCorrect) pt\(session.pointsPerCorrect == 1 ? "" : "s")/correct")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                .fixedSize()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 10)
            HStack(spacing: 8) {
                TextField("Add a team…", text: $newTeam)
                    .textFieldStyle(.roundedBorder).onSubmit { session.addTeam(newTeam); newTeam = "" }
                Button("Add") { session.addTeam(newTeam); newTeam = "" }
                    .buttonStyle(CompactButtonStyle(fill: Tidbits.Palette.mint))
                    .disabled(newTeam.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12).padding(.bottom, 8)
            Divider().overlay(Tidbits.Palette.border)
            ScrollView {
                VStack(spacing: 10) {
                    if net.isOpen {
                        HStack {
                            Text("JOINED").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                            Spacer()
                            if session.revealed == false, !net.answers.isEmpty {
                                Text("\(net.answeredTeamCount) answered").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.mintText)
                            }
                        }
                        // G7: one row per TEAM. Listing net.joined showed a table
                        // that grouped as three near-identical rows splitting its
                        // own score.
                        if net.joinedTeams.isEmpty {
                            // Wraps. In a 320pt sidebar this truncated to "…code
                            // UG6D…" — the one thing on the line a host might need
                            // to read out was the part that got cut.
                            Text("Waiting for phones to join with code \(net.code)…")
                                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(net.joinedTeams) { joinedRow($0) }
                        if !session.teams.isEmpty {
                            Divider().overlay(Tidbits.Palette.border).padding(.vertical, 4)
                            Text("IN-ROOM (PAPER)").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                        }
                    } else if session.teams.isEmpty {
                        Text("Add the teams in the room. When you reveal an answer, tap ✓ to award points, or ± to correct any score.")
                            .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).padding(.top, 20)
                    }
                    ForEach(session.standings) { team in teamRow(team) }
                }
                .padding(12)
            }
        }
        .frame(width: 320)
        .background(Tidbits.Palette.bgDeep)
    }

    /// Wave C: export the unified standings (phone + paper teams) to a CSV the host keeps.
    /// A3.8: the answer sheet — every team's submission and credit per question.
    /// A2.12: keep this night on the Mac — final standings + the answer sheet, from
    /// which the A3.11 report regenerates. Once per night: the wrap view can re-appear
    /// (a tie-break, a re-render) and a host should not collect three copies of Tuesday.
    private func archiveNight() {
        guard !archived else { return }
        archived = true
        LiveNightArchive.shared.record(
            name: session.event.name, venue: session.event.venue,
            standings: finalStandings.map { ArchivedNight.Row(name: $0.name, score: $0.score, paper: $0.paper) },
            log: session.answerLog)
    }

    private func exportAnswersCSV() {
        let csv = LiveAnswerLog.csv(session.answerLog)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "\(session.event.name) — answers.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Data(csv.utf8).write(to: url, options: .atomic) } catch {
            let alert = NSAlert()
            alert.messageText = "Could not save the answer sheet"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    private func exportResultsCSV() {
        var rows: [(name: String, score: Int, kind: String)] = []
        for (uid, team) in net.teams { rows.append((team.name, net.scores[uid] ?? 0, "phone")) }
        for t in session.teams { rows.append((t.name, t.score, "paper")) }
        rows.sort { $0.score > $1.score }
        func esc(_ s: String) -> String {
            (s.contains(",") || s.contains("\"") || s.contains("\n"))
                ? "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\"" : s
        }
        var csv = "rank,team,score,type\n"
        for (i, r) in rows.enumerated() { csv += "\(i + 1),\(esc(r.name)),\(r.score),\(r.kind)\n" }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "\(session.event.name) — results.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            // A `try?` here is a Save button that does nothing when the write fails
            // — and the host only finds out when the file is not there afterwards.
            try Data(csv.utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not save the results"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    private func teamRow(_ team: LiveTeam) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(team.name).font(.headline).foregroundStyle(Tidbits.Palette.ink).lineLimit(1)
                Text("\(team.score)").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
            }
            Spacer()
            // Award (only meaningful once revealed) + manual override (always).
            if session.revealed {
                Button { session.adjust(team.id, by: session.currentPoints) } label: { Image(systemName: "checkmark") }
                    .buttonStyle(.borderedProminent).tint(Tidbits.Palette.mint).help("Award \(session.currentPoints)")
                    .accessibilityLabel("Award \(session.currentPoints) to \(team.name)")
            }
            Button { session.adjust(team.id, by: -1) } label: { Image(systemName: "minus") }.buttonStyle(.bordered)
                .help("Take a point from \(team.name)").accessibilityLabel("Take a point from \(team.name)")
            Button { session.adjust(team.id, by: 1) } label: { Image(systemName: "plus") }.buttonStyle(.bordered)
                .help("Add a point to \(team.name)").accessibilityLabel("Add a point to \(team.name)")
            Menu {
                if session.teams.count > 1 {   // Wave C: merge a split team into another
                    Menu("Merge into…") {
                        ForEach(session.teams.filter { $0.id != team.id }) { other in
                            Button(other.name) { session.merge(team.id, into: other.id) }
                        }
                    }
                }
                if session.event.joker == true {   // A2.14: a paper table has no phone — the host plays its joker
                    Menu(session.paperJokers[team.id].map { "Joker: round \($0 + 1)" } ?? "Joker…") {
                        ForEach(session.jokerRoundsAhead, id: \.index) { r in
                            Button(r.title) { session.paperJokers[team.id] = r.index }
                        }
                        if session.paperJokers[team.id] != nil { Button("No joker") { session.paperJokers[team.id] = nil } }
                    }
                }
                Button("Remove team", role: .destructive) { session.removeTeam(team.id) }
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).frame(width: 20)
        }
        .padding(12).quietCard()
    }

    /// A phone/web-joined team: auto-scored on reveal, with ± manual override
    /// (writes back to the room), a live "answered" dot, and — for free-text rounds
    /// — the team's typed answer with an auto-match verdict + a leniency "mark
    /// correct" the host can grant on a borderline miss (§A3.3, host pain #2).
    private func joinedRow(_ team: LiveHostNet.Joined) -> some View {
        // G7: the row is a TEAM and its id is the LEADER's uid, but any member may
        // have answered. Looking the answer up by team.id alone showed "no answer"
        // for a table whose second phone submitted — the host would chase a team
        // that had already answered.
        let ans = net.teamAnswer(forTeamID: team.id)
        let q = session.current
        return VStack(alignment: .leading, spacing: 6) {
            // The name owns the row's width (a 40-char team reads in full, on two lines if it
            // must); the score sits at the trailing edge and the controls take the next line.
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if ans != nil && !session.revealed {
                    Circle().fill(Tidbits.Palette.mint).frame(width: 7, height: 7)
                }
                Text(team.name).font(.headline).foregroundStyle(Tidbits.Palette.ink).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let jr = session.jokerRound(teamName: team.name, picks: net.jokerPicks, members: net.members) {   // A2.14
                    let live = jr == session.currentRoundIndex
                    Text("JOKER · R\(jr + 1)").font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(live ? Pop.coral.on : Tidbits.Palette.inkSoft)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(live ? Tidbits.Palette.coral : Tidbits.Palette.surface))
                        .help(live ? "This table's joker round — every point counts double" : "Joker on round \(jr + 1)")
                        .accessibilityIdentifier("live.jokerBadge")
                }
                if ans?.blurred == true {   // Wave C: left the app during the question — a soft cheat signal
                    Image(systemName: "eye.trianglebadge.exclamationmark.fill").font(.system(size: 13))
                        .foregroundStyle(Tidbits.Palette.coral).help("Left the app during this question")
                }
                Spacer(minLength: 8)
                Text("\(team.score)").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
            }
            HStack(spacing: 8) {
                Spacer()
                // Leniency: for a free-text answer the matcher REJECTED, let the host accept it —
                // this team alone, or (the menu) everyone who typed the same thing (§A3.3).
                if let q, let ans, session.revealed, q.accepted != nil, !autoMatched(q, ans) {
                    if session.manuallyAccepted.contains(team.id) {
                        Label("Accepted", systemImage: "checkmark").font(.caption).foregroundStyle(Tidbits.Palette.mintText)
                    } else {
                        Menu {
                            if let typed = ans.text?.trimmingCharacters(in: .whitespacesAndNewlines), !typed.isEmpty {
                                Button("Accept “\(typed)” from everyone") { Task { await acceptFromEveryone(typed, q) } }
                            }
                        } label: {
                            Image(systemName: "checkmark")
                        } primaryAction: {
                            session.manuallyAccepted.insert(team.id)
                            Task { await net.setScore(team.id, team.score + session.currentPoints) }
                        }
                        .menuStyle(.button).buttonStyle(.borderedProminent).tint(Tidbits.Palette.mint).fixedSize()
                        .help("Mark correct (+\(session.currentPoints)) — or open the menu to accept this answer from every team")
                        .accessibilityIdentifier("live.acceptText")
                    }
                }
                Button { Task { await net.setScore(team.id, team.score - 1) } } label: { Image(systemName: "minus") }.buttonStyle(.bordered)
                    .help("Take a point from \(team.name)").accessibilityLabel("Take a point from \(team.name)")
                Button { Task { await net.setScore(team.id, team.score + 1) } } label: { Image(systemName: "plus") }.buttonStyle(.bordered)
                    .help("Add a point to \(team.name)").accessibilityLabel("Add a point to \(team.name)")
                Button { renameText = team.name; renaming = team } label: { Image(systemName: "pencil") }   // A3.12
                    .buttonStyle(.bordered)
                    .help("Rename this team on the big screen, the standings and the exports")
                    .accessibilityIdentifier("live.renameTeam")
                Button { session.toggleBlocked(team.id) } label: {   // Wave C: moderation gate — hide a bad name from the screen
                    Image(systemName: session.blockedTeams.contains(team.id) ? "eye.slash.fill" : "eye")
                }
                .buttonStyle(.bordered)
                .help(session.blockedTeams.contains(team.id) ? "Hidden from the big screen — tap to show" : "Hide this name from the big screen")
            }
            if session.blockedTeams.contains(team.id) {
                Text("Hidden from the big screen").font(.caption).foregroundStyle(Tidbits.Palette.coralText)
            }
            if let q, let ans, let typed = submittedText(q, ans) {
                HStack(spacing: 6) {
                    Image(systemName: "text.quote").font(.system(size: 11)).foregroundStyle(Tidbits.Palette.inkSoft)
                    Text(typed).font(.callout).foregroundStyle(Tidbits.Palette.ink).italic().lineLimit(2)
                    if session.revealed {
                        let credited = autoMatched(q, ans) || session.manuallyAccepted.contains(team.id)
                        Image(systemName: credited ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(credited ? Tidbits.Palette.mint : Tidbits.Palette.coral)
                    }
                }
            }
        }
        .contextMenu { Button("Rename team…") { renameText = team.name; renaming = team } }
        .padding(12).quietCard(fill: Tidbits.Palette.blue.opacity(0.08))
    }

    /// The editor's Save: the night's own copy changes, the room sees it at once, and a
    /// key fixed after reveal asks the container (which owns the scorer) to re-score (A3.13).
    private func saveEdited(_ q: Question, audio: QuestionDraft.ClipChange, video: QuestionDraft.ClipChange, note: String) {
        let old = session.current
        let keyFix = session.revealed && old.map { LiveNightHost.keyDiffers($0, q) } == true
        session.replaceCurrent(q, audio: audio, video: video, note: note)
        editingCurrent = nil
        Task {
            await net.publish(session.currentPub())
            if keyFix { session.rescoreRequested += 1 }
        }
    }

    private func acceptFromEveryone(_ typed: String, _ q: Question) async {
        await liveAcceptFromEveryone(typed, q, session: session, net: net)
    }

    /// Whether the shared scorer credits this submission (for the ✓/✗ verdict).
    private func autoMatched(_ q: Question, _ a: LiveRoom.Answer) -> Bool {
        LiveNightHost.score(q, a, shuffledOrder: session.shuffledOrder, shuffledValues: session.shuffledValues, mcqPoints: session.currentPoints) > 0
    }

    /// §A3.4 — the live per-option tally (how many teams chose each option), so the host reads
    /// the room before revealing. Host-only; the correct option is marked (the host knows it).
    private func optionCounts(_ count: Int) -> [Int] {
        var c = [Int](repeating: 0, count: count)
        for a in net.answers.values { if let ch = a.choice, c.indices.contains(ch) { c[ch] += 1 } }
        return c
    }

    @ViewBuilder private var answerDistribution: some View {
        if !session.revealed || session.currentIsPoll, let q = session.current, let opts = session.currentPub().options, !opts.isEmpty {
            let counts = optionCounts(opts.count)
            let total = max(1, counts.reduce(0, +))
            VStack(alignment: .leading, spacing: 5) {
                Text("LIVE ANSWERS").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                ForEach(Array(opts.enumerated()), id: \.offset) { i, opt in
                    let isCorrect = !session.currentIsPoll && opt == q.correctAnswer
                    HStack(spacing: 8) {
                        Text(opt).font(Tidbits.TypeRamp.l5).foregroundStyle(isCorrect ? Tidbits.Palette.mint : Tidbits.Palette.ink)
                            .frame(width: 180, alignment: .leading).lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Tidbits.Palette.surface)
                                Capsule().fill(isCorrect ? Tidbits.Palette.mint : Tidbits.Palette.blue)
                                    .frame(width: max(4, geo.size.width * CGFloat(counts[i]) / CGFloat(total)))
                            }
                        }
                        .frame(height: 14)
                        Text("\(counts[i])").font(Tidbits.TypeRamp.l6)
                            .foregroundStyle(Tidbits.Palette.inkSoft).frame(width: 24, alignment: .trailing)
                    }
                }
            }
            .padding(14)
            .chunkyCard(fill: Tidbits.Palette.bg)
        }
    }

    /// The team's submission rendered for host review (free-text shows what they typed).
    private func submittedText(_ q: Question, _ a: LiveRoom.Answer) -> String? {
        if q.accepted != nil { return a.text }
        if let c = q.closest, let n = a.number { let s = n == n.rounded() ? String(Int(n)) : String(format: "%.1f", n); return c.unit.isEmpty ? s : "\(s) \(c.unit)" }
        if let c = a.choice, q.options.indices.contains(c) { return q.options[c] }
        if let list = a.list, !list.isEmpty { return list.joined(separator: " · ") }
        return nil
    }

    // MARK: Final standings

    struct FinalRow: Identifiable { let id: String; let name: String; let score: Int; let paper: Bool }
    /// Phone tables (bar the ones the host hid) and paper teams, best first.
    private var finalStandings: [FinalRow] {
        var rows: [FinalRow] = []
        for (uid, team) in net.teams where !session.blockedTeams.contains(uid) {
            rows.append(FinalRow(id: uid, name: team.name, score: net.scores[uid] ?? 0, paper: false))
        }
        for t in session.teams { rows.append(FinalRow(id: "paper:\(t.id)", name: t.name, score: t.score, paper: true)) }
        return rows.sorted { $0.score > $1.score }
    }

    private var report: LiveNightReport {
        LiveNightReport.from(session.answerLog, teams: net.teams.count + session.teams.count)
    }

    /// A3.11: the night read back — the questions the room found hard and easy,
    /// each round's accuracy, how many tables were answering. From the sheet the
    /// host already keeps; nothing leaves the Mac.
    @ViewBuilder private var nightReport: some View {
        let r = report
        if !r.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("How the night went").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                HStack(spacing: 10) {
                    reportStat(LiveNightReport.percent(r.overallAccuracy), "answers right", Tidbits.Palette.mint)
                    reportStat(LiveNightReport.percent(r.participation), "tables answering", Tidbits.Palette.blue)
                    reportStat("\(r.questions.count)", "questions", Tidbits.Palette.coral)
                }
                if let h = r.hardest {
                    reportQuestion("Hardest", h, Tidbits.Palette.coral)
                }
                if let e = r.easiest, e.qid != r.hardest?.qid {
                    reportQuestion("Easiest", e, Tidbits.Palette.mint)
                }
                if r.rounds.count > 1 {
                    HStack(spacing: 8) {
                        ForEach(r.rounds) { rs in
                            Text("Round \(rs.round) · \(LiveNightReport.percent(rs.accuracy))")
                                .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.ink)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(Tidbits.Palette.surface))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14).quietCard(fill: Tidbits.Palette.bg)
            .accessibilityIdentifier("live.nightReport")
        }
    }
    private func reportStat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
            Text(label).font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.18)))
    }
    private func reportQuestion(_ label: String, _ q: LiveNightReport.QuestionStat, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(label.uppercased()) · \(LiveNightReport.percent(q.accuracy)) of \(q.answered) got it")
                .font(Tidbits.TypeRamp.l6).foregroundStyle(tint)
            Text(q.prompt).font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.ink).lineLimit(2)
            Text("Answer: \(q.answer)").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft).lineLimit(1)
        }
    }

    private var standings: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Final standings").font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink).padding(.top, 24)
                Text(session.event.name).font(.headline).foregroundStyle(Tidbits.Palette.inkSoft)
                // The UNIFIED standings — phone tables and paper teams together, the way the
                // projector and the CSV already had them. This list had shown paper teams
                // only, so a night of phones ended on "No teams were scored".
                let rows = finalStandings
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, team in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.inkSoft).frame(width: 30)
                        if i == 0, team.score > 0 { Image(systemName: "crown.fill").foregroundStyle(Tidbits.Palette.yellow) }   // nobody wins a night nobody scored
                        Text(team.name).font(.title2.weight(.semibold)).foregroundStyle(Tidbits.Palette.ink)
                        if team.paper { Text("paper").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft) }
                        Spacer()
                        Text("\(team.score)").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
                    }
                    .padding(16).frame(maxWidth: .infinity)
                    .quietCard(fill: i == 0 && team.score > 0 ? Tidbits.Palette.yellow.opacity(0.35) : Tidbits.Palette.surface)
                }
                if rows.isEmpty { Text("No teams were scored this night.").font(.callout).foregroundStyle(Tidbits.Palette.inkSoft) }
                nightReport   // A3.11: how the night went, from the answer sheet
                HStack(spacing: 14) {
                    if !session.tiedGroups.isEmpty {
                        Button("Break a tie…") { tieGroup = session.tiedGroups.first ?? []; showTieBreak = true }
                            .buttonStyle(.bordered).tint(Tidbits.Palette.yellow)
                    }
                    Button("Print results") { LivePrint.results(name: session.event.name, standings: finalStandings.map { LiveTeam(name: $0.name, score: $0.score) }, report: report) }
                        .buttonStyle(.bordered)
                    Button("Done", action: onClose).buttonStyle(.borderedProminent).tint(Tidbits.Palette.coral).keyboardShortcut(.cancelAction)
                }
                .padding(.top, 8)
            }
            .padding(28).frame(maxWidth: 620).frame(maxWidth: .infinity)
            // A2.12: the night is kept. The wrap is the one moment where the standings
            // and the sheet are both final, so archive here rather than chasing `finished`
            // from three call sites (Next past the last question, Jump-to-standings, the hook).
            .task { archiveNight() }
        }
        .alert("Rename team", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { team in
            TextField("Team name", text: $renameText)
            Button("Rename") { let uid = team.id, n = renameText; renaming = nil; Task { await net.rename(uid, to: n) } }
            Button("Cancel", role: .cancel) { renaming = nil }
        } message: { team in
            Text("“\(team.name)” becomes the new name on the big screen, the standings and the exports for the rest of the night. The table's phone keeps what it typed.")
        }
        .sheet(item: $editingCurrent) { draft in
            LiveQuestionEditor_macOS(draft: draft, format: session.currentRoundMode,
                                     onSave: { q, audio, video, note in saveEdited(q, audio: audio, video: video, note: note) },
                                     onCancel: { editingCurrent = nil })
        }
        .sheet(isPresented: $showTieBreak) {
            TieBreakSheet_macOS(teams: tieGroup, onResolve: { target, guesses in
                session.breakTie(target: target, guesses: guesses)
            }, onPickWinner: { winner in
                session.adjust(winner, by: 1)   // Wave C: brains-only — nudge the chosen team clear
            })
        }
    }
}

// MARK: - Tie-break sheet

/// Numeric "closest wins" tie-break (§A3.5). The host asks a number question,
/// enters the answer, then each tied team's guess; the engine picks the winner.
struct TieBreakSheet_macOS: View {
    let teams: [LiveTeam]
    let onResolve: (Double, [LiveTeam.ID: Double]) -> Void
    let onPickWinner: (LiveTeam.ID) -> Void   // Wave C: brains-only manual pick
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0   // 0 = closest number, 1 = brains-only
    @State private var target = ""
    @State private var guesses: [LiveTeam.ID: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tie-break").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
            Picker("", selection: $mode) {
                Text("Closest number").tag(0)
                Text("Brains-only").tag(1)
            }.pickerStyle(.segmented).labelsHidden()
            if mode == 0 {
                Text("Ask a number question (e.g. \u{201C}what year did the Eiffel Tower open?\u{201D}). Enter the answer, then each team's guess — closest wins.")
                    .font(.callout).foregroundStyle(Tidbits.Palette.inkSoft).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("Correct number").font(.headline).foregroundStyle(Tidbits.Palette.ink)
                    Spacer()
                    TextField("e.g. 1889", text: $target).frame(width: 120).textFieldStyle(.roundedBorder)
                }
                Divider().overlay(Tidbits.Palette.border)
                ForEach(teams) { team in
                    HStack {
                        Text(team.name).font(.headline).foregroundStyle(Tidbits.Palette.ink).lineLimit(1)
                        Spacer()
                        TextField("guess", text: Binding(get: { guesses[team.id] ?? "" }, set: { guesses[team.id] = $0 }))
                            .frame(width: 120).textFieldStyle(.roundedBorder)
                    }
                }
                HStack {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Resolve tie") {
                        let t = Double(target) ?? 0
                        var g: [LiveTeam.ID: Double] = [:]
                        for team in teams { if let v = Double(guesses[team.id] ?? "") { g[team.id] = v } }
                        onResolve(t, g); dismiss()
                    }
                    .buttonStyle(.borderedProminent).tint(Tidbits.Palette.coral)
                    .keyboardShortcut(.defaultAction).disabled(target.isEmpty)
                }
            } else {
                Text("Phones down. Ask a question aloud — first correct hand wins. Tap the team that won.")
                    .font(.callout).foregroundStyle(Tidbits.Palette.inkSoft).fixedSize(horizontal: false, vertical: true)
                ForEach(teams) { team in
                    Button { onPickWinner(team.id); dismiss() } label: {
                        HStack {
                            Text(team.name).font(.headline).foregroundStyle(Tidbits.Palette.ink)
                            Spacer()
                            Image(systemName: "crown.fill").foregroundStyle(Tidbits.Palette.yellow)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24).frame(width: 460).background(Tidbits.Palette.bg)
    }
}

// MARK: - Wave B: SFX / stinger board (synthesized — nothing licensed or bundled)

/// The host's show soundboard. Sounds are generated on the fly (simple tone + envelope
/// synthesis) and played through the Mac's current output — the venue PA when the Mac is
/// plugged into it. Closes the "run a separate soundboard app" gap.
@Observable @MainActor
final class LiveSFXBoard {
    static let shared = LiveSFXBoard()

    enum Stinger: String, CaseIterable, Identifiable {
        case correct, wrong, countdown, timeUp, fanfare
        var id: String { rawValue }
        var label: String {
            switch self {
            case .correct: return "Correct"; case .wrong: return "Wrong"
            case .countdown: return "Tick"; case .timeUp: return "Time!"; case .fanfare: return "Fanfare"
            }
        }
        var symbol: String {
            switch self {
            case .correct: return "checkmark.circle.fill"; case .wrong: return "xmark.octagon.fill"
            case .countdown: return "timer"; case .timeUp: return "bell.fill"; case .fanfare: return "party.popper.fill"
            }
        }
        /// A number-key shortcut so the host can fire a stinger without leaving the keyboard.
        var shortcut: KeyEquivalent {
            switch self {
            case .correct: return "1"; case .wrong: return "2"; case .countdown: return "3"
            case .timeUp: return "4"; case .fanfare: return "5"
            }
        }
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var buffers: [Stinger: AVAudioPCMBuffer] = [:]
    private var prepared = false
    /// The chosen output device (nil = system default). Show audio routes here — point it at
    /// the venue PA. Observable so the picker reflects the selection.
    private(set) var outputName = "System default"
    private var selectedDeviceID: AudioDeviceID?

    private init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        for s in Stinger.allCases { buffers[s] = Self.render(s, format: format) }
        // Restore a previously-chosen PA output by name (device IDs aren't stable; names are).
        if let saved = UserDefaults.standard.string(forKey: "tidbits.sfx.output"),
           let dev = Self.availableOutputs().first(where: { $0.name == saved }) {
            selectedDeviceID = dev.id; outputName = dev.name
        }
    }

    func play(_ s: Stinger) {
        guard let buf = buffers[s] else { return }
        do {
            if !prepared {
                if let id = selectedDeviceID, let unit = engine.outputNode.audioUnit {
                    var dev = id   // route to the chosen device BEFORE the engine starts
                    AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                                         kAudioUnitScope_Global, 0, &dev, UInt32(MemoryLayout<AudioDeviceID>.size))
                }
                try engine.start(); player.play(); prepared = true
            }
            player.scheduleBuffer(buf, at: nil, options: .interrupts)
        } catch { print("[SFX] play failed: \(error)") }
    }

    /// Route show audio to a device (nil = system default). Applied on the next play; if the
    /// engine is running it's torn down so the new device takes effect.
    func select(deviceID: AudioDeviceID?, name: String) {
        selectedDeviceID = deviceID
        outputName = name
        if deviceID == nil { UserDefaults.standard.removeObject(forKey: "tidbits.sfx.output") }
        else { UserDefaults.standard.set(name, forKey: "tidbits.sfx.output") }
        if engine.isRunning { player.stop(); engine.stop(); prepared = false }
    }

    /// Every current output device (id + name) — the venue PA, the Mac speakers, etc.
    static func availableOutputs() -> [(id: AudioDeviceID, name: String)] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        var result: [(AudioDeviceID, String)] = []
        for id in ids {
            var cfgAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                     mScope: kAudioDevicePropertyScopeOutput,
                                                     mElement: kAudioObjectPropertyElementMain)
            var cfgSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &cfgAddr, 0, nil, &cfgSize) == noErr, cfgSize > 0 else { continue }
            let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(cfgSize), alignment: MemoryLayout<AudioBufferList>.alignment)
            defer { raw.deallocate() }
            guard AudioObjectGetPropertyData(id, &cfgAddr, 0, nil, &cfgSize, raw) == noErr else { continue }
            let abl = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
            guard abl.reduce(0, { $0 + Int($1.mNumberChannels) }) > 0 else { continue }   // output channels only
            var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                                      mScope: kAudioObjectPropertyScopeGlobal,
                                                      mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &name) == noErr,
                  let cf = name?.takeRetainedValue() else { continue }
            result.append((id, cf as String))
        }
        return result
    }

    /// Render a stinger to a mono PCM buffer. Each note is (freq, seconds, sawtooth?); a short
    /// attack + linear release envelope keeps it click-free. freq 0 = a rest.
    private static func render(_ s: Stinger, format: AVAudioFormat) -> AVAudioPCMBuffer {
        let notes: [(f: Double, d: Double, saw: Bool)]
        switch s {
        case .correct:   notes = [(659.25, 0.11, false), (987.77, 0.20, false)]                 // E5 → B5 chime
        case .wrong:     notes = [(196.00, 0.16, true), (155.56, 0.28, true)]                   // G3 → D#3 buzz
        case .countdown: notes = [(880.0, 0.07, false)]                                          // A5 tick
        case .timeUp:    notes = [(220, 0.12, true), (0, 0.05, true), (220, 0.12, true), (0, 0.05, true), (220, 0.22, true)]
        case .fanfare:   notes = [(523.25, 0.1, false), (659.25, 0.1, false), (783.99, 0.1, false), (1046.5, 0.32, false)]
        }
        let sr = format.sampleRate
        let total = max(1, notes.reduce(0) { $0 + Int($1.d * sr) })
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total))!
        buf.frameLength = AVAudioFrameCount(total)
        let ch = buf.floatChannelData![0]
        var idx = 0
        for note in notes {
            let n = Int(note.d * sr)
            for i in 0..<n where idx < total {
                let t = Double(i) / sr
                let attack = min(1.0, t / 0.005)                    // 5ms fade-in
                let release = 1.0 - Double(i) / Double(max(n, 1))   // linear fade-out
                var sample = 0.0
                if note.f > 0 {
                    if note.saw {
                        let phase = (note.f * t).truncatingRemainder(dividingBy: 1.0)
                        sample = 2.0 * phase - 1.0
                    } else {
                        sample = sin(2.0 * .pi * note.f * t)
                    }
                }
                ch[idx] = Float(sample * attack * release * 0.45)
                idx += 1
            }
        }
        return buf
    }
}

/// Apply the host's chosen show-audio output device (persisted by name via the SFX board) to
/// an engine's output node. Call BEFORE engine.start(). No-op for the system default.
@MainActor
func applyShowOutputDevice(to engine: AVAudioEngine) {
    guard let name = UserDefaults.standard.string(forKey: "tidbits.sfx.output"),
          let dev = LiveSFXBoard.availableOutputs().first(where: { $0.name == name }),
          let unit = engine.outputNode.audioUnit else { return }
    var id = dev.id
    AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                         kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))
}

// MARK: - Wave B: audio clip playback to the venue PA (audio rounds / walk-in music)

/// Full-level clip playback on the host's chosen output device — the host opens an audio file
/// and plays it through the PA. The streamed-file core that audio rounds build on.
@Observable @MainActor
final class LiveAudioPlayer {
    static let shared = LiveAudioPlayer()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var started = false
    private var scheduled = false
    private(set) var trackName = ""
    private(set) var isPlaying = false

    private init() { engine.attach(player) }

    private var accessedURL: URL?
    /// Open a saved audio-round clip from its security-scoped bookmark (starts sandbox access;
    /// released on the next open/stop).
    func openBookmark(_ data: Data) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return }
        open(url)             // open() → stop() releases the PREVIOUS accessed url
        accessedURL = url     // ...then hold the new one
    }

    /// Load an audio file (stops anything playing). Its format drives the node connection.
    func open(_ url: URL) {
        stop()
        do {
            let f = try AVAudioFile(forReading: url)
            file = f
            trackName = url.deletingPathExtension().lastPathComponent
            engine.connect(player, to: engine.mainMixerNode, format: f.processingFormat)
        } catch { print("[Audio] open failed: \(error)"); file = nil; trackName = "" }
    }

    /// Play from the start / resume from pause; a second tap pauses.
    func togglePlay() {
        guard let file else { return }
        do {
            if isPlaying { player.pause(); isPlaying = false; LiveMusicBed.shared.restore(); return }
            if !started { applyShowOutputDevice(to: engine); try engine.start(); started = true }
            if !scheduled {
                player.scheduleFile(file, at: nil) { [weak self] in
                    Task { @MainActor in self?.isPlaying = false; self?.scheduled = false; LiveMusicBed.shared.restore() }   // A9.2: the bed comes back
                }
                scheduled = true
            }
            player.play(); isPlaying = true
            LiveMusicBed.shared.duck()   // A9.2: the bed ducks under the clip
        } catch { print("[Audio] play failed: \(error)") }
    }

    func stop() {
        player.stop(); if engine.isRunning { engine.stop() }
        isPlaying = false; started = false; scheduled = false
        LiveMusicBed.shared.restore()
        if let u = accessedURL { u.stopAccessingSecurityScopedResource(); accessedURL = nil }
    }
}

// MARK: - Wave B: looping music bed (walk-in / between-round ambiance)

/// A looping background music bed at a low level — walk-in music, between-round ambiance — on
/// the routed output, independent of the SFX board and clip player (a clip plays over it).
@Observable @MainActor
final class LiveMusicBed {
    static let shared = LiveMusicBed()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var accessedURL: URL?
    private var started = false
    private(set) var trackName = ""
    private(set) var isPlaying = false
    var volume: Float = 0.35 { didSet { engine.mainMixerNode.outputVolume = max(0, min(1, ducked ? volume * Self.duckFactor : volume)) } }
    /// A9.2 (punch list 14): the bed drops to a quarter under a clip and comes
    /// back when the clip ends — the host never reaches for the slider mid-show.
    static let duckFactor: Float = 0.25
    private(set) var ducked = false
    func duck() { guard isPlaying, !ducked else { return }; ducked = true; engine.mainMixerNode.outputVolume = max(0, min(1, volume * Self.duckFactor)) }
    func restore() { guard ducked else { return }; ducked = false; engine.mainMixerNode.outputVolume = max(0, min(1, volume)) }

    private init() { engine.attach(player) }

    func open(_ url: URL) {
        stop()
        do {
            let f = try AVAudioFile(forReading: url)
            file = f; trackName = url.deletingPathExtension().lastPathComponent
            engine.connect(player, to: engine.mainMixerNode, format: f.processingFormat)
        } catch { print("[MusicBed] open failed: \(error)"); file = nil; trackName = "" }
    }

    func openBookmark(_ data: Data) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return }
        open(url); accessedURL = url
    }

    func toggle() {
        guard file != nil else { return }
        if isPlaying { player.pause(); isPlaying = false; return }
        do {
            if !started {
                applyShowOutputDevice(to: engine); try engine.start()
                engine.mainMixerNode.outputVolume = volume; started = true; scheduleLoop()
            }
            player.play(); isPlaying = true
        } catch { print("[MusicBed] play failed: \(error)") }
    }

    func stop() {
        player.stop(); if engine.isRunning { engine.stop() }
        isPlaying = false; started = false
        if let u = accessedURL { u.stopAccessingSecurityScopedResource(); accessedURL = nil }
    }

    /// Re-schedule the file each time it finishes so it loops for any length of clip.
    private func scheduleLoop() {
        guard let file else { return }
        player.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor in if self?.isPlaying == true { self?.scheduleLoop() } }
        }
    }
}

// MARK: - Wave B: video questions (played on the big screen)

/// A video clip for a video-round question, shown on the BIG SCREEN (the room watches) via
/// AVKit. The host loads + plays it; the big screen renders whatever is loaded here.
@Observable @MainActor
final class LiveVideoPlayer {
    static let shared = LiveVideoPlayer()

    private(set) var player: AVPlayer?
    private(set) var hasVideo = false
    private var accessedURL: URL?

    private var endObserver: NSObjectProtocol?
    func open(_ url: URL) {
        stop()
        let p = AVPlayer(url: url)
        player = p
        hasVideo = true
        // A9.2: the bed comes back the moment the clip ends, not when the host notices.
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { _ in
            Task { @MainActor in LiveMusicBed.shared.restore() }
        }
    }

    func openBookmark(_ data: Data) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return }
        open(url); accessedURL = url
    }

    func play() { player?.seek(to: .zero); player?.play(); LiveMusicBed.shared.duck() }
    func pause() { player?.pause(); LiveMusicBed.shared.restore() }

    func stop() {
        player?.pause(); player = nil; hasVideo = false
        if let o = endObserver { NotificationCenter.default.removeObserver(o); endObserver = nil }
        LiveMusicBed.shared.restore()
        if let u = accessedURL { u.stopAccessingSecurityScopedResource(); accessedURL = nil }
    }
}
#endif

#if os(macOS)
import AppKit

/// Offline design-observability: render the real cockpit (with a mock session) to a PNG so the
/// UI can be inspected without driving a live event. Gated by the TIDBITS_SNAPSHOT env var
/// (see the app entry) — never runs in normal use.
enum LiveCockpitSnapshot {
    @MainActor static func writePNG(to path: String) {
        func q(_ p: String, _ opts: [String]) -> Question {
            Question(id: UUID().uuidString, prompt: p, options: opts, correctIndex: 0, categoryID: "history",
                     difficulty: 3, explanation: "A quick note on why that's the answer.", sourceTitle: "", sourceURL: nil, templateID: "mcq")
        }
        let round = LiveRound(title: "Round 1 — General Knowledge", format: .classic, categoryID: "history",
                              questions: [q("In what year did the Berlin Wall fall?", ["1989", "1991", "1987", "1990"]),
                                          q("Who painted the Mona Lisa?", ["Leonardo da Vinci", "Michelangelo", "Raphael", "Donatello"])])
        let event = LiveEvent(name: "Thursday Night Trivia", venue: "The Anchor", rounds: [round])
        let session = LiveHostSession(event: event)
        let net = LiveHostNet()
        let coord = LiveHostCoordinator()
        let view = LiveHostView_macOS(session: session, net: net, onClose: {})
            .environment(coord)
            .frame(width: 1280, height: 820)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let img = renderer.nsImage, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
#endif
