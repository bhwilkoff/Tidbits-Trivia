package com.learningischange.tidbitstrivia.data

import org.junit.Assert.assertEquals
import org.junit.Test

/** A game played offline is added to what the cloud holds, never written over it. */
class ProfileLedgerTest {
    private val cloud = PlayerIdentity.Profile(
        "Ann", 1L, "seed", PlayerIdentity.Rating(1400.0, 40, false),
        PlayerIdentity.Streak(5, 9, "2027-01-10", 1), PlayerIdentity.Stats(40, 280, 200, 2, 1))

    private fun game(day: String) = PlayerIdentity.Game("a", null, day, 6, 7, live = false, liveNight = false)

    @Test fun keepsTheOtherDevicesTotals() {
        val after = PlayerIdentity.applyGame(cloud, game("2027-01-11"))
        assertEquals(41, after.stats.gamesPlayed)
        assertEquals(287, after.stats.questionsAnswered)
        assertEquals(6, after.streak.current)
    }

    @Test fun anOlderGameDoesNotMoveTheStreakBack() {
        val after = PlayerIdentity.applyGame(cloud, game("2027-01-08"))
        assertEquals(5, after.streak.current)
        assertEquals("2027-01-10", after.streak.lastPlayedDay)
        assertEquals(41, after.stats.gamesPlayed)
    }
}
