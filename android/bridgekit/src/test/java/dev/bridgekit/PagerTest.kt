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
        assertEquals("https://e.test/29", request.sides.url(Pager.PREVIOUS))
        assertNull(request.sides.url(Pager.NEXT))
        assertTrue(request.again)
        assertEquals(
            PagerTouch(turns = true, pulls = true, top = 120.5f, visible = 90f, at = PagerTouch.Row(540.0, 90.0)),
            PagerTouch.decode("""{"turns":true,"pulls":true,"top":120.5,"visible":90,"at":{"value":540,"y":90}}""")
        )
        assertEquals(PagerTouch(visible = 90f), PagerTouch.decode("""{"visible":90}"""))
        assertEquals(PagerTouch(top = 10f), PagerTouch.decode("""{"top":10,"at":null}"""))
    }

    @Test
    fun decodesWhatIsPastTheEnds() {
        val request = PagerRequest.decode("""{"above":null,"below":{"label":"Luis","detail":"3 bookings"},"pull":"Keep on","release":"Let go"}""")!!
        assertNull(request.other(Pager.ABOVE))
        assertEquals(PagerOther("Luis", "3 bookings"), request.other(Pager.BELOW))
        assertEquals("Let go", request.release)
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

    @Test
    fun aRepeatOfAnotherPageIsNotTheSame() {
        val request = PagerRequest(above = PagerOther("Ana"), position = 1.0)
        assertTrue(request.isSamePage(request.copy(again = true)))
        assertFalse(request.isSamePage(PagerRequest(below = PagerOther("Luis"), position = 1.0, again = true)))
    }

    @Test
    fun aFailureMayBeLeaving() {
        assertTrue(PagerFailure.decode("""{"leaving":true}""")!!.leaving)
        assertFalse(PagerFailure.decode("{}")!!.leaving)
    }

    private class FakePage : PagerAhead {
        override var url: String? = null
        override var page: PagerPage? = null
        override var isLoading = false
        var loads = 0

        override fun load(url: String) {
            this.url = url
            page = null
            isLoading = true
            loads++
        }

        fun arrive(day: Int) {
            assertEquals("$day", url)
            page = PagerPage(top = 0f, previous = "${day - 1}", next = "${day + 1}", html = "<p>$day</p>")
            isLoading = false
        }
    }

    private fun sides(day: Int) = PagerSides("${day - 1}", "${day + 1}")
    private fun PagerRow<FakePage>.urls() = pages.mapValues { it.value.url }

    @Test
    fun quickSwipesInARowGoAPageEach() {
        var made = 0
        val row = PagerRow { made++; FakePage() }
        row.load(sides(10), again = true)
        assertEquals(mapOf(-1 to "9", 1 to "11"), row.urls())
        row.pages.getValue(1).arrive(11)

        for (place in 1..3) {
            row.turn(Pager.NEXT)
            assertEquals(place, row.index)
            assertEquals("${10 + place}", row.current?.url)
            // The one after it is on its way already.
            assertEquals("${11 + place}", row.pages.getValue(place + 1).url)
            row.pages.getValue(place + 1).arrive(11 + place)
        }
        assertTrue(made <= 4)

        // The web has the page: the ones beside it only change places.
        val after = row.pages.getValue(4)
        val before = row.pages.getValue(2)
        val loads = after.loads
        row.load(sides(13), again = false)
        assertEquals(0, row.index)
        assertTrue(after === row.pages[1])
        assertTrue(before === row.pages[-1])
        // Kept for turning around.
        assertEquals("11", row.pages.getValue(-2).url)
        assertEquals(loads, after.loads)

        // A page that came again may have changed: they are loaded again.
        row.load(sides(13), again = true)
        assertNull(row.pages.getValue(1).page)
        assertEquals("14", row.pages.getValue(1).url)
    }

    @Test
    fun onePageMoreIsLoadedWhereTheSwipesGo() {
        val row = PagerRow { FakePage() }
        row.load(sides(10), again = true, further = true)
        assertEquals(mapOf(-1 to "9", 1 to "11"), row.urls())
        val eleven = row.pages.getValue(1).apply { arrive(11) }
        assertTrue(row.isReady(eleven))
        val twelve = row.pages.getValue(2).apply { arrive(12) }
        assertEquals("12", twelve.url)

        row.turn(Pager.NEXT)
        assertTrue(twelve === row.pages[2])
        val thirteen = row.pages.getValue(3).apply { arrive(13) }
        assertEquals("13", thirteen.url)
        val loads = thirteen.loads

        // The web has the page: they only change places.
        row.load(sides(11), again = false, further = true)
        assertTrue(twelve === row.pages[1])
        assertTrue(thirteen === row.pages[2])
        assertEquals(loads, thirteen.loads)

        // Turning around, the one more is on the other side.
        row.pages.getValue(-1).arrive(10)
        row.turn(Pager.PREVIOUS)
        val nine = row.pages.getValue(-2).apply { arrive(9) }
        assertEquals("9", nine.url)
        assertTrue(row.isReady(nine))
        assertEquals("8", row.pages.getValue(-3).url)
    }

    @Test
    fun aSwipeWaitsForAPageThatHasNotLoaded() {
        val row = PagerRow { FakePage() }
        row.load(sides(10), again = true)
        row.turn(Pager.NEXT)
        assertNull(row.sides)
        assertNull(row.pages[2])

        val page = row.current!!
        page.arrive(11)
        assertTrue(row.isReady(page))
        assertEquals(sides(11), row.sides)
        assertEquals("12", row.pages.getValue(2).url)
    }

    @Test
    fun aPageOnItsWayIsNotAskedForAgain() {
        val row = PagerRow { FakePage() }
        row.load(sides(10), again = true)
        row.pages.getValue(1).arrive(11)
        row.turn(Pager.NEXT)
        val twelve = row.pages.getValue(2)
        row.load(sides(11), again = false)
        assertTrue(twelve === row.pages[1])
        assertEquals(1, twelve.loads)

        // One that couldn't be loaded is.
        twelve.isLoading = false
        row.load(sides(11), again = false)
        assertTrue(row.pages.getValue(1).isLoading)
    }

    @Test
    fun aSwipeBackReturnsToTheFirstPage() {
        val row = PagerRow { FakePage() }
        row.load(sides(10), again = true)
        row.pages.getValue(1).arrive(11)
        row.turn(Pager.NEXT)
        row.turn(Pager.PREVIOUS)
        assertEquals(0, row.index)
        assertNull(row.current)
        assertEquals(sides(10), row.sides)
        assertEquals(mapOf(-1 to "9", 1 to "11", 2 to "12"), row.urls())
        assertTrue(row.clear().isNotEmpty())
        assertTrue(row.pages.isEmpty())
    }

    @Test
    fun aTurnEndsWithItsOwnPage() {
        val first = PagerTurning(PagerRequest("9", "11"), Pager.NEXT, "11", goesOn = false)
        assertFalse(first.isPage(PagerRequest("9", "11", again = true), "10"))
        assertTrue(first.isPage(PagerRequest("10", "12"), "11"))
        // After several swipes, not with one passed on the way.
        val third = PagerTurning(PagerRequest("9", "11"), Pager.NEXT, "13", goesOn = true)
        assertFalse(third.isPage(PagerRequest("11", "13"), "12"))
        assertTrue(third.isPage(PagerRequest("12", "14"), "13"))
    }

    @Test
    fun decodesAPageLoadedAhead() {
        assertEquals(PagerPage(80f, "a", null, "<p>"), PagerPage.decode("""{"top":80,"previous":"a","html":"<p>"}"""))
        assertTrue(PagerRequest.decode("""{"urls":true}""")!!.urls)
        assertFalse(PagerRequest.decode("""{"next":"a"}""")!!.urls)
    }
}
