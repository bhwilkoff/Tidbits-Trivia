import Foundation
import Testing

/// R-DAILY-1: quitting a Daily part way must not hand out a second attempt.
@MainActor
struct DailyResumeTests {

    @Test func aDailyLeftHalfWayResumesWithTheSameScore() throws {
        let defaults = try #require(UserDefaults(suiteName: "DailyResumeTests"))
        defaults.removePersistentDomain(forName: "DailyResumeTests")
        let set = ["daily-1", "daily-2", "daily-3"].map { TestStore.question($0) }
        func start() -> GameEngine {
            let e = GameEngine(defaults: defaults)
            e.startCustom(mode: .daily, category: .named("mixed"), questions: set, dailyDay: "2026-01-01")
            return e
        }
        let first = start()
        first.submit(set[0].correctIndex)
        let score = first.score
        first.quit()

        let second = start()
        defer { second.quit() }
        #expect(second.index == 1)
        #expect(second.score == score)
        #expect(second.answered.count == 1)
        let stored = defaults.data(forKey: DailyRun.key) ?? Data()
        #expect(DailyRun.continueLabel(stored, day: "2026-01-01") == "Continue, 2 of 7")
    }
}
