package com.learningischange.tidbitstrivia.data

import org.junit.Assert.assertEquals
import org.junit.Test

class DailyMidnightTest {
    /** A Daily begun at 11:59 counts for its own day, so the next one still extends the streak. */
    @Test fun aDailyFinishedAfterMidnightKeepsTheStreak() {
        // Dealt on the 2nd, finished on the 3rd: it is the 2nd's.
        val late = streakAfterDaily("2026-03-01", 3, day = "2026-03-02")
        assertEquals(4 to "2026-03-02", late)
        val next = streakAfterDaily(late!!.second, late.first, day = "2026-03-03")
        assertEquals(5 to "2026-03-03", next)
    }
}
