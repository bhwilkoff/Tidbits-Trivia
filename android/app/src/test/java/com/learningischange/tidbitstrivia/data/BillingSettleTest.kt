package com.learningischange.tidbitstrivia.data

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Play refunds a purchase the app has not acknowledged within three days. These hold the
 * app to acknowledging every paid Club purchase it is shown, however it finished: in the
 * paywall, while the app was closed, or on another device. If one fails, a member has paid
 * and is about to lose Club and get an unexplained refund.
 */
class BillingSettleTest {

    private fun settle(vararg owned: Owned, ack: (Owned) -> Boolean = { true }): Pair<Boolean, List<Owned>> {
        val asked = ArrayList<Owned>()
        val club = runBlocking { settleOwned(owned.toList(), { it }) { asked += it; ack(it) } }
        return club to asked
    }

    @Test fun `a paid purchase nobody acknowledged is acknowledged and is Club`() {
        val paid = Owned(club = true, paid = true, acknowledged = false)
        val (club, asked) = settle(paid)
        assertEquals(listOf(paid), asked)
        assertTrue(club)
    }

    @Test fun `a member whose acknowledgement failed keeps Club and is asked again next time`() {
        val paid = Owned(club = true, paid = true, acknowledged = false)
        val (club, asked) = settle(paid, ack = { false })
        assertTrue(club)
        assertEquals(1, asked.size)
        assertEquals(1, settle(paid, ack = { false }).second.size)
    }

    @Test fun `a pending purchase is not Club and is not acknowledged`() {
        val (club, asked) = settle(Owned(club = true, paid = false, acknowledged = false))
        assertFalse(club)
        assertTrue(asked.isEmpty())
    }

    @Test fun `an acknowledged purchase is Club and is not acknowledged twice`() {
        val (club, asked) = settle(Owned(club = true, paid = true, acknowledged = true))
        assertTrue(club)
        assertTrue(asked.isEmpty())
    }

    @Test fun `a purchase of something else is left alone`() {
        val (club, asked) = settle(Owned(club = false, paid = true, acknowledged = false))
        assertFalse(club)
        assertTrue(asked.isEmpty())
    }
}
