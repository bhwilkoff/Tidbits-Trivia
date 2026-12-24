import Foundation
import Testing

/// The four decisions that cost a player their account, their totals, or their money.
struct AccountSafetyTests {

    @Test func testOnlyARejectedSessionIsDiscarded() {
        #expect(FirebaseRTDB.isDeadSession(status: 400, body: #"{"error":{"message":"INVALID_REFRESH_TOKEN"}}"#))
        #expect(FirebaseRTDB.isDeadSession(status: 400, body: #"{"error":{"message":"USER_NOT_FOUND"}}"#))
        #expect(!FirebaseRTDB.isDeadSession(status: 503, body: "Service Unavailable"))
        #expect(!FirebaseRTDB.isDeadSession(status: 429, body: "QUOTA_EXCEEDED"))
        #expect(!FirebaseRTDB.isDeadSession(status: 400, body: "API key not valid"))
    }

    @Test func testQueuedGameAddsToAnotherDevicesTotals() {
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
        #expect(merged.stats.gamesPlayed == 10)
        #expect(merged.stats.correct == 5)
        #expect(merged.streak.lastPlayedDay == "2026-06-10")   // an old game never rewinds the streak
        #expect(merged.streak.current == 4)
    }

    @Test func testAGameBelongsOnlyToTheProfileItWasPlayedUnder() {
        let game = PlayerIdentity.PendingGame(key: "account", day: "2026-06-08", correct: 1, total: 1, live: false, liveNight: false)
        #expect(game.belongs(to: "account"))
        #expect(!game.belongs(to: "someone-else"))
    }

    @Test func testLapsedAndRefundedSubscriptionsAreACleanNo() {
        let now = Date(timeIntervalSince1970: 1_000)
        #expect(StoreKitStore.hasLapsed(expires: Date(timeIntervalSince1970: 999), revoked: nil, now: now))
        #expect(StoreKitStore.hasLapsed(expires: nil, revoked: now, now: now))
        #expect(!StoreKitStore.hasLapsed(expires: Date(timeIntervalSince1970: 1_001), revoked: nil, now: now))
        #expect(!StoreKitStore.hasLapsed(expires: nil, revoked: nil, now: now))      // lifetime
    }

    /// Chips pass their fill as a plain Color; if the match ever fails, the words go white on yellow.
    @Test func testEveryPopIsRecognizedByItsFill() {
        for pop in Pop.allCases { #expect(Pop.on(fill: pop.fill) == pop.on) }
        #expect(Pop.on(fill: Tidbits.Palette.coral) == Tidbits.Palette.inkFixed)
    }

    @Test func testAPhoneWithASlowClockStillCounts() {
        // The phone says 90 s before the room opened; the server says after.
        #expect(LiveHostNet.isThisSession(ts: 910_000, sv: 1_000_500, localStart: 1_000_000, serverStart: 1_000_000))
        #expect(!LiveHostNet.isThisSession(ts: 1_000_500, sv: 990_000, localStart: 1_000_000, serverStart: 1_000_000))
        #expect(LiveHostNet.isThisSession(ts: 910_000, sv: nil, localStart: 1_000_000, serverStart: nil))
        #expect(!LiveHostNet.isThisSession(ts: 100, sv: nil, localStart: 1_000_000, serverStart: nil))
    }
}
