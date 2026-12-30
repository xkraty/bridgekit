package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** pager's messages and the rules of its drag. */
class PagerTest {
    @Test
    fun decodesTheSidesAndTheTouch() {
        val request = PagerRequest.decode("""{"previous":"https://e.test/29","next":null,"rtl":false,"haptic":"selection","again":true,"extra":1}""")!!
        assertEquals("https://e.test/29", request.url(Pager.PREVIOUS))
        assertNull(request.url(Pager.NEXT))
        assertTrue(request.again)
        assertEquals(
            PagerTouch(true, 120.5f, 90f, PagerTouch.Row(540.0, 90.0)),
            PagerTouch.decode("""{"turns":true,"top":120.5,"visible":90,"at":{"value":540,"y":90}}""")
        )
        assertEquals(PagerTouch(visible = 90f), PagerTouch.decode("""{"visible":90}"""))
        assertEquals(PagerTouch(top = 10f), PagerTouch.decode("""{"top":10,"at":null}"""))
    }

    @Test
    fun aRepeatHasTheSameSides() {
        val request = PagerRequest(previous = "a", next = "b")
        assertTrue(request.hasSameSides(request.copy(again = true)))
        assertFalse(request.hasSameSides(PagerRequest(previous = "b", next = "c")))
    }

    @Test
    fun draggingLeftBringsTheNextPageUnlessItReadsRightToLeft() {
        assertEquals(Pager.NEXT, PagerRequest().direction(-10f))
        assertEquals(Pager.PREVIOUS, PagerRequest().direction(10f))
        assertEquals(Pager.PREVIOUS, PagerRequest(rtl = true).direction(-10f))
    }

    @Test
    fun aFlingTurnsAndAFlingBackDoesNot() {
        assertTrue(Pager.turns(-30f, -900f, 400f, 400f))
        assertFalse(Pager.turns(-300f, 900f, 400f, 400f))
        assertTrue(Pager.turns(201f, 0f, 400f, 400f))
        assertFalse(Pager.turns(199f, 0f, 400f, 400f))
    }

    @Test
    fun anEndResists() {
        val pulled = Pager.resisted(300f, 400f)
        assertTrue(pulled > 0 && pulled < 150)
        assertEquals(-pulled, Pager.resisted(-300f, 400f), 0.001f)
        assertEquals(0f, Pager.resisted(300f, 0f), 0f)
    }

    @Test
    fun aNeighbourStartsLevelWithThePage() {
        assertEquals(Pager.Placement(330f, 0f), Pager.placement(300f, 120f, 150f))
        assertEquals(Pager.Placement(0f, 40f), Pager.placement(0f, 120f, 80f))
        assertEquals(Pager.Placement(300f, 0f), Pager.placement(300f, 120f, null))
    }
}
