import Testing

/// Settings > Relaxed timer (Decision 065, iOS-DESIGN §14.9).
@MainActor
struct RelaxedTimerTests {

    private func engine(relaxed: Bool) -> GameEngine { GameEngine(relaxedTimer: { relaxed }) }

    private func start(_ e: GameEngine, _ mode: GameMode, sharedClock: Bool = false) {
        e.startCustom(mode: mode, category: .named("science"),
                      questions: [TestStore.question("relaxed-1")], sharedClock: sharedClock)
    }

    @Test func doublesASoloPerQuestionClock() {
        let off = engine(relaxed: false), on = engine(relaxed: true)
        start(off, .classic); start(on, .classic)
        defer { off.quit(); on.quit() }
        #expect(off.displayClockBudget == 20)
        #expect(on.displayClockBudget == 40)
        #expect(on.remaining > 39 && on.remaining <= 40)
    }

    @Test func doublesAShapeClockInASoloNightButNotAHostPacedOne() {
        let question = [TestStore.question("relaxed-2")]
        let solo = engine(relaxed: true), hosted = engine(relaxed: true)
        solo.startCustom(mode: .mix, category: .named("mixed"), questions: question)
        hosted.startNight(plan: NightPlan(rounds: []), category: .named("mixed"),
                          questions: question, hostPaced: true)
        defer { solo.quit(); hosted.quit() }
        #expect(solo.displayClockBudget == 40)
        #expect(hosted.clockScale == 1)
    }

    @Test(arguments: [GameMode.daily, .timeAttack])
    func neverTouchesTheDailyOrAGlobalClock(mode: GameMode) {
        let e = engine(relaxed: true)
        start(e, mode)
        defer { e.quit() }
        #expect(e.clockScale == 1)
        #expect(e.displayClockBudget == (mode.globalClockSeconds ?? mode.perQuestionSeconds))
    }

    @Test func neverAppliesToASharedClockAndDoesNotStick() {
        let e = engine(relaxed: true)
        start(e, .classic, sharedClock: true)
        #expect(e.displayClockBudget == 20)
        start(e, .classic)
        #expect(e.displayClockBudget == 40)
        e.quit()
    }

    @Test func theExtraTimeNeverScores() {
        // Speed is measured against the STANDARD 20 s clock, so an answer at 30 s on a
        // relaxed 40 s clock earns the base points and no speed bonus.
        #expect(Scoring.points(correct: true, secondsTaken: 30, budget: 20, streak: 1) == Scoring.base)
        #expect(Scoring.points(correct: true, secondsTaken: 2, budget: 20, streak: 1) > Scoring.base)
    }
}
