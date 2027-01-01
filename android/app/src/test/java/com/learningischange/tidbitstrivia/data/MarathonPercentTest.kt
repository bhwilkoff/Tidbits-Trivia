package com.learningischange.tidbitstrivia.data

import org.junit.Assert.assertEquals
import org.junit.Test

class MarathonPercentTest {
    // MEASURES (copy): the Marathon result states the change its two percents show, +9% from 65% to 74%
    // IF RED (2): fix before merging; the screen would state a wrong figure beside the right ones
    // SEEN RED: android/app/src/main/java/com/learningischange/tidbitstrivia/data/Marathon.kt: `percent - since.percent` -> `((accuracy - since.accuracy) * 100).roundToInt()`
    // EXPECTS: docs/SCREENS.md, Marathon result: "Score, accuracy, and the change since last time"
    @Test
    fun theChangeSinceLastRunIsTheDifferenceOfThePercentsShown() {
        fun run(correct: Int) = MarathonScore(0L, 0, correct, 200, 1.0, emptyList())
        assertEquals(65, run(130).percent)
        assertEquals(74, run(147).percent)
        assertEquals(9, run(147).percentChange(since = run(130)))
    }
}
