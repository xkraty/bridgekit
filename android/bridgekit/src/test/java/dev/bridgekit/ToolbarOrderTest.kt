package dev.bridgekit

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ToolbarOrderTest {
    // MenuBuilder throws for an order whose top 16 bits aren't a category it
    // knows; search crashed with Int.MIN_VALUE (0.10.1 to 0.13.1).
    @Test fun ordersCarryNoCategory() {
        assertTrue(ToolbarOrder.isValid(ToolbarOrder.SEARCH))
        assertTrue(ToolbarOrder.isValid(ToolbarOrder.SHARE))
        (0..100).forEach { assertTrue(ToolbarOrder.isValid(ToolbarOrder.navButton(it))) }
        assertTrue(ToolbarOrder.isValid(ToolbarOrder.navButton(Int.MAX_VALUE)))
    }

    @Test fun theOldExtremesAreInvalid() {
        assertFalse(ToolbarOrder.isValid(Int.MIN_VALUE))
        assertFalse(ToolbarOrder.isValid(Int.MAX_VALUE))
    }

    @Test fun searchFirstShareLast() {
        assertTrue(ToolbarOrder.SEARCH < ToolbarOrder.navButton(0))
        assertTrue(ToolbarOrder.navButton(0) < ToolbarOrder.navButton(1))
        assertTrue(ToolbarOrder.navButton(Int.MAX_VALUE) < ToolbarOrder.SHARE)
    }
}
