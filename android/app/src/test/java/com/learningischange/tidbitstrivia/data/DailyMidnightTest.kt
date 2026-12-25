package com.learningischange.tidbitstrivia.data

import org.junit.Assert.assertEquals
import org.junit.Test

class DailyMidnightTest {
    /** A Daily begun at 11:59 counts for its own day, so the next one still extends the streak. */
    @Test fun aDailyFinishedAfterMidnightKeepsTheStreak() {
        val late = streakAfterDaily("2026-03-01", 3, runDay = "2026-03-02", finishDay = "2026-03-03")
        assertEquals(4 to "2026-03-02", late)
        val next = streakAfterDaily(late!!.second, late.first, runDay = "2026-03-03", finishDay = "2026-03-03")
        assertEquals(5 to "2026-03-03", next)
    }
}
