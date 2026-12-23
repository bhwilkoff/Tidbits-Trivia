import XCTest

/// The four decisions that cost a player their account, their totals, or their money.
final class AccountSafetyTests: XCTestCase {

    func testOnlyARejectedSessionIsDiscarded() {
        XCTAssertTrue(FirebaseRTDB.isDeadSession(status: 400, body: #"{"error":{"message":"INVALID_REFRESH_TOKEN"}}"#))
        XCTAssertTrue(FirebaseRTDB.isDeadSession(status: 400, body: #"{"error":{"message":"USER_NOT_FOUND"}}"#))
        XCTAssertFalse(FirebaseRTDB.isDeadSession(status: 503, body: "Service Unavailable"))
        XCTAssertFalse(FirebaseRTDB.isDeadSession(status: 429, body: "QUOTA_EXCEEDED"))
        XCTAssertFalse(FirebaseRTDB.isDeadSession(status: 400, body: "API key not valid"))
    }

    func testQueuedGameAddsToAnotherDevicesTotals() {
        var cloud = PlayerIdentity.Profile(
            name: "A", createdAt: 0, avatarSeed: "s",
            rating: .init(value: PlayerIdentity.Rating.start, games: 0, provisional: true),
            streak: .init(current: 0, longest: 0, lastPlayedDay: "", freezes: 0),
            stats: .init(gamesPlayed: 0, questionsAnswered: 0, correct: 0, liveNights: 0, venuesVisited: 0))
        cloud.stats.gamesPlayed = 9
        cloud.streak.lastPlayedDay = "2026-06-10"
        cloud.streak.current = 4
        let late = PlayerIdentity.PendingGame(key: "k", day: "2026-06-08", correct: 5, total: 7, live: false, liveNight: false)
        let merged = PlayerIdentity.apply(late, to: cloud)
        XCTAssertEqual(merged.stats.gamesPlayed, 10)
        XCTAssertEqual(merged.stats.correct, 5)
        XCTAssertEqual(merged.streak.lastPlayedDay, "2026-06-10")   // an old game never rewinds the streak
        XCTAssertEqual(merged.streak.current, 4)
    }

    func testAGameBelongsOnlyToTheProfileItWasPlayedUnder() {
        let game = PlayerIdentity.PendingGame(key: "account", day: "2026-06-08", correct: 1, total: 1, live: false, liveNight: false)
        XCTAssertTrue(game.belongs(to: "account"))
        XCTAssertFalse(game.belongs(to: "someone-else"))
    }

    func testLapsedAndRefundedSubscriptionsAreACleanNo() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(StoreKitStore.hasLapsed(expires: Date(timeIntervalSince1970: 999), revoked: nil, now: now))
        XCTAssertTrue(StoreKitStore.hasLapsed(expires: nil, revoked: now, now: now))
        XCTAssertFalse(StoreKitStore.hasLapsed(expires: Date(timeIntervalSince1970: 1_001), revoked: nil, now: now))
        XCTAssertFalse(StoreKitStore.hasLapsed(expires: nil, revoked: nil, now: now))      // lifetime
    }

    func testAPhoneWithASlowClockStillCounts() {
        // The phone says 90 s before the room opened; the server says after.
        XCTAssertTrue(LiveHostNet.isThisSession(ts: 910_000, sv: 1_000_500, localStart: 1_000_000, serverStart: 1_000_000))
        XCTAssertFalse(LiveHostNet.isThisSession(ts: 1_000_500, sv: 990_000, localStart: 1_000_000, serverStart: 1_000_000))
        XCTAssertTrue(LiveHostNet.isThisSession(ts: 910_000, sv: nil, localStart: 1_000_000, serverStart: nil))
        XCTAssertFalse(LiveHostNet.isThisSession(ts: 100, sv: nil, localStart: 1_000_000, serverStart: nil))
    }
}
