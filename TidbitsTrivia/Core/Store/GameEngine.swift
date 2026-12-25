import SwiftUI
import Observation

/// Drives one game from first question to summary. UI-agnostic: every
/// platform's game view observes this same engine (Core never imports
/// per-platform UI). Multiplayer modes will wrap an array of these or
/// drive a shared one over the network — the per-player loop is identical.
@Observable
@MainActor
final class GameEngine {

    enum Phase: Equatable {
        case idle
        case loading
        case roundIntro      // a Trivia Night round is about to start (owner: rounds must be FELT)
        case playing
        case reveal          // answer shown, "learn the fact" visible
        case finished
    }

    // Configuration
    private(set) var mode: GameMode = .classic
    /// A round someone else chose the questions for (a saved quiz, an
    /// expedition stage, a replayed story). It never posts to a leaderboard.
    private(set) var curated = false
    private(set) var category: TriviaCategory = .named("mixed")
    /// Which calendar day this Daily is for (nil for every other mode) — the
    /// archive plays past days; the recorder keys the result to THIS day.
    private(set) var dailyDay: String?
    /// The local day, injectable so a test can cross midnight.
    var today: () -> String = { QuestionProvider.dayKey() }
    /// The day this run began: a Daily that crosses midnight stays that day's.
    private var startedOn = ""
    /// Trivia Night plan (bar-trivia mode only) — the rounds being played, so the
    /// UI can show round headers / end-of-round beats. nil in every other mode.
    private(set) var nightPlan: NightPlan? = nil

    // Live state
    private(set) var phase: Phase = .idle
    private(set) var questions: [Question] = []
    private(set) var index: Int = 0
    private(set) var score: Int = 0
    private(set) var streak: Int = 0
    private(set) var maxStreak: Int = 0
    private(set) var answered: [AnsweredQuestion] = []
    private(set) var lastAnswer: AnsweredQuestion?
    private(set) var chosenIndex: Int?

    // Networked Trivia Night (host-paced, everyone-plays — Decision 033). When
    // `hostPaced`, the engine does NOT auto-advance and HOLDS the reveal: after an
    // answer it sits in `.reveal` with `awaitingReveal == true` (the answer hidden
    // behind a "waiting for the host" beat) until the host calls `releaseReveal()`.
    // `onLocalAnswer` fires when this device locks an answer (index, running score,
    // correct) so the coordinator can report it to the host. nil/false otherwise.
    private(set) var hostPaced = false
    private(set) var awaitingReveal = false
    var onLocalAnswer: ((Int, Int, Bool) -> Void)?

    // Stake mode: the remaining confidence-chip budget and the chip committed
    // to the current question (0 = not yet staked). Unused in other modes.
    private(set) var stakeTiers: [StakeTier] = []
    private(set) var currentStake: Int = 0
    // Stake mode: per-tier hits/total this round, for the calibration readout
    // (F1) — "did my Sure chips actually land?" Keyed by chip value.
    private(set) var stakeOutcomes: [Int: StakeOutcome] = [:]

    // Closest Call (M5): the live slider value and the points the last guess earned.
    private(set) var currentGuess: Double = 0
    private(set) var lastGuessPoints: Int = 0

    // Ordering (Q4): the player's working arrangement + points the last order earned.
    private(set) var currentOrder: [String] = []
    private(set) var lastOrderPoints: Int = 0

    // Matching (Q5): shuffled value column, per-key assignment (value index), the
    // currently-selected key (tap key then value to link), and points earned.
    private(set) var matchValues: [String] = []
    private(set) var matchAssign: [Int?] = []
    private(set) var matchSelectedKey: Int?
    private(set) var lastMatchPoints: Int = 0

    // Type-the-answer (Q6): the player's typed input (unused on tvOS, which self-marks).
    var typedText: String = ""

    // Enumeration (Q8): which answer groups have been named this puzzle, and the
    // canonical names in find-order (for the fill-grid + the recap of misses).
    private(set) var enumFilled: Set<Int> = []
    private(set) var enumNamed: [String] = []
    var enumLastHit: Bool = false   // last submit matched — drives a flash in the UI

    // Weak-Spot Arena (Club): per-question "why you're seeing this" reason,
    // keyed by question ID. Empty outside `.weakSpot`.
    private(set) var weakSpotReasons: [String: String] = [:]

    // Clocks
    private(set) var remaining: Double = 0      // seconds left on the active clock
    private var clockBudget: Double = 0
    private var questionStart: Date = .now
    private var globalDeadline: Date?
    private var ticker: Task<Void, Never>?

    // Relaxed timer (Decision 065): read once as each game starts, and never for a
    // game whose clock someone else shares (CPU, duel, a live-night rehearsal).
    private var relaxed = false
    private let relaxedTimerSetting: () -> Bool

    private let defaults: UserDefaults
    /// Set while the quit question is up, so the clock waits for the answer.
    private var pausedAt: Date?

    init(relaxedTimer: @escaping () -> Bool = { GameSettings.relaxedTimer }, defaults: UserDefaults = .standard) {
        relaxedTimerSetting = relaxedTimer
        self.defaults = defaults
    }

    func pause() {
        if pausedAt == nil { pausedAt = .now }
    }

    func resume() {
        guard let pausedAt else { return }
        let held = Date().timeIntervalSince(pausedAt)
        questionStart += held
        globalDeadline? += held
        self.pausedAt = nil
    }

    /// Quitting now would throw answers away. A Marathon saves every answer, and a
    /// single re-asked question has no round to lose.
    var quitNeedsConfirm: Bool {
        !hostPaced && mode != .marathon && questions.count > 1 && !answered.isEmpty
            && (phase == .playing || phase == .reveal || phase == .roundIntro)
    }

    // MARK: Daily resume (R-DAILY-1)

    private func saveDailyRun() {
        guard mode == .daily, let day = dailyDay else { return }
        var runs = DailyRun.all(defaults.data(forKey: DailyRun.key) ?? Data())
        runs[day] = DailyRun(
            answers: answered.map { .init(id: $0.question.id, chosen: $0.chosenIndex, seconds: $0.secondsTaken) },
            score: score, streak: streak, maxStreak: maxStreak)
        defaults.set(try? JSONEncoder().encode(runs), forKey: DailyRun.key)
    }

    private func clearDailyRun() {
        guard mode == .daily, let day = dailyDay else { return }
        var runs = DailyRun.all(defaults.data(forKey: DailyRun.key) ?? Data())
        runs[day] = nil
        defaults.set(try? JSONEncoder().encode(runs), forKey: DailyRun.key)
    }

    /// Picks up at the next question with the same score. False when that was the last one.
    private func restoreDailyRun() -> Bool {
        guard mode == .daily, let day = dailyDay,
              let run = DailyRun.all(defaults.data(forKey: DailyRun.key) ?? Data())[day] else { return true }
        let byID = Dictionary(questions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        answered = run.answers.compactMap { a in
            byID[a.id].map { AnsweredQuestion(question: $0, chosenIndex: a.chosen, secondsTaken: a.seconds) }
        }
        lastAnswer = answered.last
        score = run.score; streak = run.streak; maxStreak = run.maxStreak
        index = answered.count
        return index < questions.count
    }

    /// Doubles a per-question clock when relaxed. Never the Daily (it feeds a shared
    /// board), never a global clock (Time Attack's clock IS the score), never a
    /// host-paced night. Scoring is untouched: speed is measured against the mode's
    /// standard `perQuestionSeconds`, so the extra time earns nothing.
    var clockScale: Double {
        relaxed && !hostPaced && mode != .daily && mode.globalClockSeconds == nil ? 2 : 1
    }

    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var progress: Double {
        guard mode == .classic || mode == .daily else { return 0 }
        return questions.isEmpty ? 0 : Double(index) / Double(questions.count)
    }
    var loadFailed: Bool { phase == .idle && questions.isEmpty && triedLoad }
    private var triedLoad = false

    // MARK: Trivia Night helpers (bar-trivia mode)

    /// The round the current question belongs to (nil outside Trivia Night).
    var currentRound: NightRound? {
        guard let plan = nightPlan, let ri = current?.roundIndex,
              plan.rounds.indices.contains(ri) else { return nil }
        return plan.rounds[ri]
    }
    var currentRoundNumber: Int { (current?.roundIndex ?? 0) + 1 }
    var roundCount: Int { nightPlan?.rounds.count ?? 0 }

    /// If the current question is the LAST of its round, the round coming next —
    /// drives the "Round N done · up next: …" end-of-round beat. nil otherwise.
    var nextRoundAfterCurrent: NightRound? {
        guard let plan = nightPlan, let ri = current?.roundIndex else { return nil }
        let nextIdx = index + 1
        guard questions.indices.contains(nextIdx), let nextRi = questions[nextIdx].roundIndex,
              nextRi != ri, plan.rounds.indices.contains(nextRi) else { return nil }
        return plan.rounds[nextRi]
    }

    /// The clock budget to DISPLAY for the current question — shape-derived for a
    /// Trivia Night (which mixes shapes), the flat per-mode value otherwise.
    var displayClockBudget: Double {
        if let global = mode.globalClockSeconds { return global }
        if mode == .barTrivia || mode == .mix { return Self.shapeBudget(current) * clockScale }
        return (mode.perQuestionSeconds ?? 30) * clockScale
    }

    // MARK: Lifecycle

    /// Custom Mix: the Customize sheet's multi-select — shapes shuffled together.
    func startMix(modes: [GameMode], category: TriviaCategory) async {
        self.mode = .mix
        self.category = category
        self.dailyDay = nil
        phase = .loading
        triedLoad = true
        reset()
        let qs = await QuestionProvider.shared.mixQuestions(modes: modes, category: category,
                                                            count: GameMode.mix.questionCount)
        questions = qs
        guard !qs.isEmpty else { phase = .idle; return }
        beginQuestion()
    }

    func start(mode: GameMode, category: TriviaCategory, review: [Question] = [], dailyDay: String? = nil,
               sharedClock: Bool = false) async {
        self.mode = mode
        self.category = category
        startedOn = today()
        self.dailyDay = mode == .daily ? (dailyDay ?? startedOn) : nil
        phase = .loading
        triedLoad = true
        reset(sharedClock: sharedClock)
        var qs = await QuestionProvider.shared.questions(mode: mode, category: category, dailyDay: self.dailyDay)
        // Store-screenshot runs must never roll dice (R-SHOT-3, docs/STORE-SCREENSHOTS.md):
        // a random draw put a Holocaust question in the reveal slot of a listing. No-op in
        // production — TIDBITS_SCREENED is never set there.
        if DebugHooks.screenedQuestions {
            let pool = CorpusDatabase.shared.questions(categoryID: "mixed", excluding: [], limit: 6000)
            let screened = ScreenshotQuestions.pick(from: pool, count: max(qs.count, 1))
            if !screened.isEmpty { qs = screened }
        }
        if !review.isEmpty { qs = Self.weave(fresh: qs, review: review) }
        questions = qs
        QuestionProvider.shared.markSeen(qs.map(\.id))
        guard !qs.isEmpty else { phase = .idle; return }
        guard restoreDailyRun() else { endGame(); return }
        if let global = mode.globalClockSeconds {
            globalDeadline = Date().addingTimeInterval(global)
        }
        beginQuestion()
    }

    /// Start a game from a pre-built question set (live "create a quiz").
    /// `reasons` is Weak-Spot Arena's per-question "why you're seeing this"
    /// (empty for every other custom launch).
    /// `sharedClock` (here and on `start` / `startNight`): another player plays against
    /// this clock, so Settings > Relaxed timer does not apply.
    func startCustom(mode: GameMode, category: TriviaCategory, questions: [Question], reasons: [String: String] = [:],
                     sharedClock: Bool = false, dailyDay: String? = nil) {
        self.mode = mode
        self.category = category
        startedOn = today()
        self.dailyDay = mode == .daily ? dailyDay : nil
        phase = .loading
        triedLoad = true
        reset(sharedClock: sharedClock)
        curated = true
        self.weakSpotReasons = reasons
        self.questions = questions
        QuestionProvider.shared.markSeen(questions.map(\.id))
        guard !questions.isEmpty else { phase = .idle; return }
        guard restoreDailyRun() else { endGame(); return }
        if let global = mode.globalClockSeconds {
            globalDeadline = Date().addingTimeInterval(global)
        }
        beginQuestion()
    }

    /// Start a configurable Trivia Night ("bar trivia") from a pre-built,
    /// round-tagged mixed question list (see `QuestionProvider.nightQuestions`).
    /// Runs through the same shape-routing loop as every other mode — a night is
    /// just a question stream whose shapes change round to round.
    /// `hostPaced` runs the night as networked local multiplayer (Decision 033):
    /// the engine holds each reveal and never auto-advances — the host drives
    /// `releaseReveal()` / `advance()` for everyone. Solo / pass-and-play pass false.
    func startNight(plan: NightPlan, category: TriviaCategory, questions: [Question], hostPaced: Bool = false,
                    sharedClock: Bool = false) {
        self.mode = .barTrivia
        self.category = category
        phase = .loading
        triedLoad = true
        reset(sharedClock: sharedClock)
        self.hostPaced = hostPaced
        self.nightPlan = plan
        self.questions = questions
        QuestionProvider.shared.markSeen(questions.map(\.id))
        guard !questions.isEmpty else { phase = .idle; return }
        beginQuestion()
    }

    private func reset(sharedClock: Bool = false) {
        relaxed = !sharedClock && relaxedTimerSetting()
        nightPlan = nil
        curated = false
        hostPaced = false; awaitingReveal = false
        index = 0; score = 0; streak = 0; maxStreak = 0
        answered = []; lastAnswer = nil; chosenIndex = nil; globalDeadline = nil; pausedAt = nil
        stakeTiers = mode == .stake
            ? GameMode.stakeBudget.map { StakeTier(value: $0.value, label: $0.label, remaining: $0.count) }
            : []
        currentStake = 0
        stakeOutcomes = [:]
        weakSpotReasons = [:]
    }

    /// Interleave due review questions among fresh ones (count stays stable;
    /// interleaving is a desirable difficulty — better than blocking them).
    private static func weave(fresh: [Question], review: [Question]) -> [Question] {
        let freshIDs = Set(fresh.map(\.id))
        let inject = review.filter { !freshIDs.contains($0.id) }.prefix(max(1, fresh.count / 4))
        guard !inject.isEmpty, fresh.count > inject.count else { return fresh }
        var result = fresh
        for (i, q) in inject.enumerated() {
            let pos = min(result.count - 1, (i + 1) * result.count / (inject.count + 1))
            result[pos] = q
        }
        return result
    }

    /// The last round an interstitial was shown for — each round intro fires once.
    private var introducedRound: Int? = nil

    /// The round the pending interstitial describes.
    var introRound: NightRound? {
        guard let ri = current?.roundIndex, let plan = nightPlan, plan.rounds.indices.contains(ri) else { return nil }
        return plan.rounds[ri]
    }

    /// Confirm the interstitial — actually begin the round's first question.
    func startRound() {
        guard phase == .roundIntro else { return }
        introducedRound = current?.roundIndex
        beginQuestion()
    }

    private func beginQuestion() {
        // A solo/pass night HOLDS on a round interstitial when a new round begins
        // (host-paced nights are paced by the host; autopilot drives straight through).
        if mode == .barTrivia, !hostPaced, !DebugHooks.autopilot,
           let ri = current?.roundIndex, ri != introducedRound {
            phase = .roundIntro
            ticker?.cancel()
            return
        }
        // A rendered marathon photographs the screen but has no idea what is ON
        // it — a flagged frame could not be tied back to the question that
        // produced it. Emitting each question as it is PRESENTED means every
        // question the player actually saw gets content-audited, not just the
        // one frame in sixty that is kept. No-op outside the marathon.
        if DebugHooks.marathonGames != nil, let q = current {
            let json = QuestionProvider.playJSON(game: -1, mode: mode, cat: category, index: index, q: q)
            print("SHOWN\t\(json)")
        }
        chosenIndex = nil
        currentStake = 0
        if let spec = current?.closest { currentGuess = ((spec.min + spec.max) / 2).rounded() }
        if let order = current?.ordering { currentOrder = Self.shuffledDistinct(order) }
        if let m = current?.matching {
            matchValues = Self.shuffledDistinct(m.values)
            matchAssign = Array(repeating: nil, count: m.keys.count)
            matchSelectedKey = nil
        }
        if current?.accepted != nil { typedText = "" }
        if current?.enumerate != nil { enumFilled = []; enumNamed = []; enumLastHit = false; typedText = "" }
        awaitingReveal = false
        phase = .playing
        questionStart = .now
        // Trivia Night mixes shapes within one run, so the clock comes from the
        // current question's SHAPE, not a single per-mode value.
        clockBudget = (mode == .barTrivia || mode == .mix
            ? Self.shapeBudget(current)
            : (mode.perQuestionSeconds ?? (globalRemaining() ?? 30))) * clockScale
        remaining = globalRemaining() ?? clockBudget
        startTicker()
    }

    /// Per-question time budget for a Trivia Night, by the question's shape —
    /// estimation/ordering/matching/enumeration deserve longer than a snap MCQ.
    static func shapeBudget(_ q: Question?) -> Double {
        guard let q else { return 25 }
        if q.enumerate != nil { return 60 }
        if q.matching != nil { return 40 }
        if q.ordering != nil { return 35 }
        if q.closest != nil { return 25 }
        if q.accepted != nil { return 25 }
        if q.imageURL != nil { return 22 }
        return 20
    }

    private func activeBudget() -> Double {
        if let g = globalRemaining() { return g }
        return mode.perQuestionSeconds ?? 30
    }

    private func globalRemaining() -> Double? {
        guard let d = globalDeadline else { return nil }
        return max(0, d.timeIntervalSinceNow)
    }

    // MARK: Ticking

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        guard phase == .playing, pausedAt == nil else { return }
        if let g = globalRemaining() {
            remaining = g
            if g <= 0 { endGame(); return }
        } else {
            let elapsed = Date().timeIntervalSince(questionStart)
            remaining = max(0, clockBudget - elapsed)
            if remaining <= 0 {
                // Dispatch the timeout by the question's SHAPE, not the mode, so
                // a Trivia Night (which mixes shapes) times out each question
                // correctly. Single-shape modes resolve identically.
                forceTimeoutSubmit()
            }
        }
    }

    // MARK: Stake

    /// Commit a confidence chip to the current question (Stake mode). Re-pickable
    /// until the answer is locked — choosing a new tier refunds the previous one.
    func setStake(_ value: Int) {
        guard mode == .stake, phase == .playing else { return }
        guard let i = stakeTiers.firstIndex(where: { $0.value == value }), stakeTiers[i].remaining > 0 else { return }
        if currentStake != 0, let p = stakeTiers.firstIndex(where: { $0.value == currentStake }) {
            stakeTiers[p].remaining += 1
        }
        stakeTiers[i].remaining -= 1
        currentStake = value
    }

    var stakeLabel: String { stakeTiers.first { $0.value == currentStake }?.label ?? "" }

    // MARK: Closest Call

    /// Move the estimate slider (Closest Call). Clamped to the question's domain.
    func setGuess(_ value: Double) {
        guard phase == .playing, let spec = current?.closest else { return }
        currentGuess = Swift.min(spec.max, Swift.max(spec.min, value))
    }

    /// Lock in the estimate — proximity scoring, adds-only (Decision 022).
    func submitGuess() {
        guard phase == .playing, let q = current, let spec = q.closest else { return }
        ticker?.cancel()
        let pts = spec.points(for: currentGuess)
        let close = spec.isClose(currentGuess)
        lastGuessPoints = pts
        let taken = Date().timeIntervalSince(questionStart)
        // chosenIndex == correctIndex (0) when close enough, so the emoji grid
        // and records read it as a hit; the score is the proximity points.
        let answer = AnsweredQuestion(question: q, chosenIndex: close ? 0 : 1, secondsTaken: taken)
        answered.append(answer)
        lastAnswer = answer
        if close {
            streak += 1; maxStreak = max(maxStreak, streak); Haptics.correct()
        } else {
            streak = 0; Haptics.wrong()
        }
        score += pts
        finishReveal()
    }

    // MARK: Ordering

    /// Shuffle so the start order isn't already correct (a free win otherwise).
    private static func shuffledDistinct(_ order: [String]) -> [String] {
        guard order.count > 1 else { return order }
        var s = order
        for _ in 0..<6 { s.shuffle(); if s != order { break } }
        return s
    }

    /// Move an item up (toward the top) or down in the working arrangement.
    func moveOrderItem(_ index: Int, up: Bool) {
        guard phase == .playing, current?.ordering != nil, currentOrder.indices.contains(index) else { return }
        let target = up ? index - 1 : index + 1
        guard currentOrder.indices.contains(target) else { return }
        currentOrder.swapAt(index, target)
    }

    /// Partial credit for an arrangement, measured ABOVE CHANCE.
    ///
    /// The old rule paid `40 * (1 - inversions/maxInversions)`, which sounds fair
    /// and is not: a shuffled board already has about half its pairs in the right
    /// relative order, so it starts at half marks. Measured by playing every mode
    /// to lose, a player who never touched the board scored 93–154 of a possible
    /// 240 — In Order paid more for doing nothing than most modes pay for playing
    /// well, and its scores could not be compared with any other mode's.
    ///
    /// Now the random baseline is the zero: half the pairs right earns nothing,
    /// and everything above that is scaled back up to the full 40. Still
    /// adds-only — the floor is 0, never negative (Decision 022).
    static func orderPoints(inversions: Int, maxInversions: Int) -> Int {
        guard maxInversions > 0 else { return 0 }
        let share = 1 - Double(inversions) / Double(maxInversions)   // 1 = perfect, ~0.5 = chance
        return Int((Double(40) * max(0, (share - 0.5) / 0.5)).rounded())
    }

    /// Lock in the arrangement — partial credit by inversion count (adds-only).
    func submitOrder() {
        guard phase == .playing, let q = current, let correct = q.ordering else { return }
        ticker?.cancel()
        let rank = Dictionary(uniqueKeysWithValues: correct.enumerated().map { ($0.element, $0.offset) })
        var inversions = 0
        for i in 0..<currentOrder.count {
            for j in (i + 1)..<currentOrder.count {
                if let a = rank[currentOrder[i]], let b = rank[currentOrder[j]], a > b { inversions += 1 }
            }
        }
        let maxInv = correct.count * (correct.count - 1) / 2
        let pts = Self.orderPoints(inversions: inversions, maxInversions: maxInv)
        lastOrderPoints = pts
        let perfect = inversions == 0
        let taken = Date().timeIntervalSince(questionStart)
        let answer = AnsweredQuestion(question: q, chosenIndex: perfect ? 0 : 1, secondsTaken: taken)
        answered.append(answer)
        lastAnswer = answer
        if perfect { streak += 1; maxStreak = max(maxStreak, streak); Haptics.correct() }
        else { streak = 0; Haptics.wrong() }
        score += pts
        finishReveal()
    }

    // MARK: Matching

    /// Tap a key (left column) to select it; the next value tap links to it.
    func selectMatchKey(_ keyIndex: Int) {
        guard phase == .playing, current?.matching != nil else { return }
        matchSelectedKey = (matchSelectedKey == keyIndex) ? nil : keyIndex
    }

    /// Tap a value (right column) — links it to the selected key (1:1: clears the
    /// value from any other key, and the key's prior value).
    func assignMatchValue(_ valueIndex: Int) {
        guard phase == .playing, current?.matching != nil, let key = matchSelectedKey,
              matchAssign.indices.contains(key) else { return }
        for i in matchAssign.indices where matchAssign[i] == valueIndex { matchAssign[i] = nil }
        matchAssign[key] = valueIndex
        matchSelectedKey = nil
    }

    /// The value currently linked to a key, or nil.
    func matchedValue(forKey keyIndex: Int) -> String? {
        guard matchAssign.indices.contains(keyIndex), let v = matchAssign[keyIndex],
              matchValues.indices.contains(v) else { return nil }
        return matchValues[v]
    }

    /// Lock in — partial credit by correct links (adds-only).
    func submitMatch() {
        guard phase == .playing, let q = current, let m = q.matching else { return }
        ticker?.cancel()
        var correct = 0
        for (k, key) in m.keys.enumerated() where matchedValue(forKey: k) == m.values[k] { _ = key; correct += 1 }
        let pts = m.keys.isEmpty ? 0 : Int((Double(40) * Double(correct) / Double(m.keys.count)).rounded())
        lastMatchPoints = pts
        let perfect = correct == m.keys.count
        let taken = Date().timeIntervalSince(questionStart)
        let answer = AnsweredQuestion(question: q, chosenIndex: perfect ? 0 : 1, secondsTaken: taken)
        answered.append(answer)
        lastAnswer = answer
        if perfect { streak += 1; maxStreak = max(maxStreak, streak); Haptics.correct() }
        else { streak = 0; Haptics.wrong() }
        score += pts
        finishReveal()
    }

    // MARK: Type-the-answer

    /// Submit the typed input (iOS/web/Android) — matched against the accepted set.
    func submitText() {
        guard let q = current, let acc = q.accepted else { return }
        resolveTyped(correct: Self.matchesAccepted(typedText, acc))
    }

    /// tvOS self-mark (text entry is a keyboard wall there): the player recalls,
    /// reveals, and honestly reports — active recall without typing.
    func markTyped(correct: Bool) {
        guard current?.accepted != nil else { return }
        resolveTyped(correct: correct)
    }

    private func resolveTyped(correct: Bool) {
        guard phase == .playing, let q = current else { return }
        ticker?.cancel()
        let taken = Date().timeIntervalSince(questionStart)
        let answer = AnsweredQuestion(question: q, chosenIndex: correct ? 0 : 1, secondsTaken: taken)
        answered.append(answer)
        lastAnswer = answer
        if correct {
            streak += 1; maxStreak = max(maxStreak, streak)
            score += Scoring.points(correct: true, secondsTaken: taken,
                                    budget: mode.perQuestionSeconds ?? 25, streak: streak)
            Haptics.correct()
        } else {
            streak = 0; Haptics.wrong()
        }
        finishReveal()
    }

    // MARK: Enumeration (Q8)

    /// Submit one typed guess for the current list puzzle. Fills the first
    /// unfilled group any of whose aliases match; +1 to the score per fill
    /// (count-scored, like Sweep — the list you fill IS the score). Returns
    /// whether it matched. Already-found or wrong inputs are no-ops.
    @discardableResult
    func submitEnumGuess(_ text: String) -> Bool {
        guard phase == .playing, let spec = current?.enumerate else { return false }
        typedText = ""
        let n = Self.normalizeType(text)
        guard !n.isEmpty else { enumLastHit = false; return false }
        for (i, group) in spec.groups.enumerated() where !enumFilled.contains(i) {
            if group.contains(where: { Self.normalizeType($0) == n }) {
                enumFilled.insert(i)
                enumNamed.append(group.first ?? "")
                score += 1
                enumLastHit = true
                Haptics.correct()
                if enumFilled.count == spec.groups.count { finishEnum() }
                return true
            }
        }
        enumLastHit = false
        Haptics.wrong()
        return false
    }

    /// tvOS recall-self-mark: the player thinks of names (no keyboard at ten
    /// feet), then reports how many they could name. Mirrors the type-answer
    /// fallback — honesty-based, the way flashcards are.
    func selfMarkEnum(_ count: Int) {
        guard phase == .playing, let spec = current?.enumerate else { return }
        let c = Swift.min(Swift.max(0, count), spec.groups.count)
        enumFilled = Set(0..<c)
        enumNamed = spec.displayNames.prefix(c).map { $0 }
        score += c
        finishEnum()
    }

    /// Finalize the current puzzle (timeout, all-found, or self-mark) and reveal.
    func finishEnum() {
        guard phase == .playing, let q = current, let spec = q.enumerate else { return }
        ticker?.cancel()
        let got = enumFilled.count
        // Synthetic chosenIndex for the emoji grid / records: a "hit" if you
        // named at least half the set; the real reward is the count (already scored).
        let hit = got > 0 && got * 2 >= spec.total
        let answer = AnsweredQuestion(question: q, chosenIndex: hit ? 0 : 1, secondsTaken: clockBudget - remaining)
        answered.append(answer)
        lastAnswer = answer
        finishReveal()
    }

    static func matchesAccepted(_ input: String, _ accepted: [String]) -> Bool {
        let n = normalizeType(input)
        guard !n.isEmpty else { return false }
        return accepted.contains { normalizeType($0) == n }
    }

    /// Normalize for free-text comparison: fold diacritics, lowercase, keep only
    /// alphanumerics + spaces, collapse runs, drop a leading "the ".
    static func normalizeType(_ s: String) -> String {
        var t = s.folding(options: .diacriticInsensitive, locale: .current).lowercased()
        t = t.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        if t.hasPrefix("the ") { t = String(t.dropFirst(4)) }
        return t
    }

    // MARK: Answering

    func submit(_ choice: Int?) {
        guard phase == .playing, let q = current else { return }
        // In Stake mode a chip must be committed before a manual answer counts
        // (a timeout, choice == nil, still resolves as a miss with no chip spent).
        if mode == .stake, currentStake == 0, choice != nil { return }
        ticker?.cancel()
        chosenIndex = choice
        let taken = Date().timeIntervalSince(questionStart)
        let answer = AnsweredQuestion(question: q, chosenIndex: choice, secondsTaken: taken)
        answered.append(answer)
        lastAnswer = answer

        if mode == .stake, currentStake != 0 {
            var o = stakeOutcomes[currentStake] ?? StakeOutcome(hits: 0, total: 0)
            o.total += 1
            if answer.isCorrect { o.hits += 1 }
            stakeOutcomes[currentStake] = o
        }

        if answer.isCorrect {
            streak += 1
            maxStreak = max(maxStreak, streak)
            // Stake: the reward IS the chip you bet (no speed/streak multiplier —
            // it's calibration, not a race). Sweep: +1 per correct — the score IS
            // the count of the set you filled, beat-your-own-best (no speed bonus,
            // so the grid stays an honest tally). Other modes: speed-aware scoring.
            switch mode {
            case .stake: score += currentStake
            case .sweep: score += 1
            case .ladder:
                // Climb bonus: harder rungs (F3 derived difficulty) pay more.
                let d = DifficultyOverlay.shared.difficulty(for: q)
                score += Scoring.points(correct: true, secondsTaken: taken,
                                        budget: mode.perQuestionSeconds ?? clockBudget, streak: streak) + (d - 1) * 10
            default:
                score += Scoring.points(correct: true, secondsTaken: taken,
                                        budget: mode.perQuestionSeconds ?? clockBudget, streak: streak)
            }
            Haptics.correct()
        } else {
            streak = 0
            Haptics.wrong()
            if mode == .survival { phase = .reveal; return }   // reveal then end
        }
        finishReveal()
    }

    /// Land in the reveal phase after an answer. In a networked host-paced night
    /// the answer is HELD (`awaitingReveal`) behind a "waiting for the host" beat
    /// and this device reports its result to the host; solo/pass-and-play reveal
    /// immediately. Either way the phase is `.reveal` so the views switch the same.
    private func finishReveal() {
        saveDailyRun()
        if hostPaced {
            awaitingReveal = true
            if let a = lastAnswer { onLocalAnswer?(index, score, a.isCorrect) }
        }
        phase = .reveal
    }

    /// Host-paced: the host revealed — drop the hold so the answer shows. A device
    /// that never answered is force-submitted as a miss first, so everyone reveals
    /// together regardless of who was mid-thought.
    func releaseReveal() {
        guard hostPaced else { return }
        if phase == .playing { forceTimeoutSubmit() }
        awaitingReveal = false
    }

    /// Host-paced: jump every device to a specific question (the host's `begin`).
    func goToQuestion(_ i: Int) {
        ticker?.cancel()
        guard questions.indices.contains(i) else { endGame(); return }
        index = i
        beginQuestion()
    }

    /// Host-paced: the host ended the night for everyone.
    func finishExternally() { endGame() }

    /// Resolve the current question with no further input, by its SHAPE (a clock
    /// timeout, or a host reveal that caught a slow player). Single-shape modes
    /// resolve identically.
    private func forceTimeoutSubmit() {
        if current?.closest != nil { submitGuess() }
        else if current?.ordering != nil { submitOrder() }
        else if current?.matching != nil { submitMatch() }
        else if current?.accepted != nil { submitText() }
        else if current?.enumerate != nil { finishEnum() }
        else { submit(nil) }
    }

    /// Advance from the reveal screen to the next question (or finish).
    func advance() {
        // Survival ends on the first wrong answer.
        if mode == .survival, let a = lastAnswer, !a.isCorrect { endGame(); return }
        if let g = globalRemaining(), g <= 0 { endGame(); return }
        index += 1
        if index >= questions.count {
            // Time Attack / Survival keep going while the supply lasts.
            if mode == .timeAttack && (globalRemaining() ?? 0) > 0 {
                endGame(); return   // ran out of loaded questions
            }
            endGame(); return
        }
        beginQuestion()
    }

    private func endGame() {
        ticker?.cancel()
        clearDailyRun()
        phase = .finished
    }

    func quit() {
        ticker?.cancel()
        phase = .idle
        reset()
        questions = []
    }

    // MARK: Summary

    var summary: GameSummary {
        let correct = answered.filter(\.isCorrect).count
        return GameSummary(
            mode: mode, category: category, score: score,
            correct: correct, total: answered.count, maxStreak: maxStreak,
            answered: answered, stakeOutcomes: stakeOutcomes,
            dailyDay: GameSummary.archiveDay(dailyDay, today: startedOn), curated: curated, playedDay: dailyDay)
    }
}

/// An unfinished Daily, saved after every answer and keyed by day. Views read the
/// stored data through `@AppStorage(DailyRun.key)` so their cards stay current.
struct DailyRun: Codable {
    struct Answer: Codable {
        let id: String
        let chosen: Int?
        let seconds: Double
    }
    var answers: [Answer]
    var score: Int
    var streak: Int
    var maxStreak: Int

    static let key = "dailyRuns"

    static func all(_ data: Data) -> [String: DailyRun] {
        (try? JSONDecoder().decode([String: DailyRun].self, from: data)) ?? [:]
    }

    /// "Continue, 3 of 7" for a run left half way, or nil.
    static func continueLabel(_ data: Data, day: String) -> String? {
        guard let run = all(data)[day] else { return nil }
        let total = GameMode.daily.questionCount
        return "Continue, \(min(run.answers.count + 1, total)) of \(total)"
    }
}

extension View {
    /// Asked before a round with answers in it is thrown away. The clock waits.
    func quitRoundAlert(isPresented: Binding<Bool>, game: GameEngine, onQuit: @escaping () -> Void) -> some View {
        alert("Quit this round?", isPresented: isPresented) {
            Button("Keep playing", role: .cancel) {}
            Button("Quit", role: .destructive, action: onQuit)
        }
        .onChange(of: isPresented.wrappedValue) { _, asking in
            if asking { game.pause() } else { game.resume() }
        }
    }
}

/// One confidence tier in Stake mode's budget: a point value, a friendly
/// label, and how many chips of this tier remain to spend in the round.
struct StakeTier: Identifiable, Sendable, Hashable {
    let value: Int
    let label: String
    var remaining: Int
    var id: Int { value }
}

/// One confidence tier's outcome in a Stake round (F1 calibration).
struct StakeOutcome: Sendable, Hashable, Codable {
    var hits: Int
    var total: Int
}

/// Immutable end-of-game payload — drives the results + recap screens and
/// the record/leaderboard writes.
struct GameSummary: Sendable {
    let mode: GameMode
    let category: TriviaCategory
    let score: Int
    let correct: Int
    let total: Int
    let maxStreak: Int
    let answered: [AnsweredQuestion]
    var stakeOutcomes: [Int: StakeOutcome] = [:]
    /// The PAST day a Daily archive run was for; nil for the live Daily and every
    /// other mode. Archive plays record to their own day and never touch the streak.
    var dailyDay: String? = nil

    /// The engine always knows which day it dealt; the summary carries it only when
    /// that day was not today when the run began, which is what the global board and its invite test for.
    static func archiveDay(_ day: String?, today: String) -> String? {
        day == today ? nil : day
    }
    var curated: Bool = false
    /// The day whose set a Daily run dealt, today's or an archive day; nil for other modes.
    var playedDay: String? = nil

    var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    var missed: [AnsweredQuestion] { answered.filter { !$0.isCorrect } }
}
