package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShownPageTest {
    private val page = ShownPage("bridgekit--title-menu")
    private val scripts = mutableListOf<String>()
    private var removed = false

    /** A visit finished with [url] showing; the page answers the element check with [answer]. */
    private fun visitFinished(url: String?, answer: String? = "false") {
        page.visitFinished(
            pageUrl = { url },
            evaluate = { script, callback -> scripts += script; callback(answer) },
            remove = { removed = true; page.removed() }
        )
    }

    @Test
    fun theSamePageKeepsItsDecorationWithoutAsking() {
        page.shown("https://example.test/agenda")

        visitFinished("https://example.test/agenda")

        assertFalse(removed)
        assertTrue(scripts.isEmpty())
    }

    @Test
    fun anotherPageWithoutTheElementTakesTheDecorationOff() {
        // The previous screen's page decorated this screen, which then cold-booted its own.
        page.shown("https://example.test/agenda")

        visitFinished("https://example.test/schedule")

        assertTrue(removed)
        assertEquals(listOf("""document.querySelector('[data-controller~="bridgekit--title-menu"]') !== null"""), scripts)
    }

    @Test
    fun anotherPageWithTheElementKeepsItForItsOwnConnect() {
        page.shown("https://example.test/agenda")

        visitFinished("https://example.test/agenda?date=2026-12-01", answer = "true")

        assertFalse(removed)
    }

    @Test
    fun aRedirectedPageKeepsItsDecoration() {
        // The destination's location is /schedule; the page that sent "connect" is where it redirected.
        page.shown("https://example.test/schedule/week")

        visitFinished("https://example.test/schedule/week")

        assertFalse(removed)
        assertTrue(scripts.isEmpty())
    }

    @Test
    fun anAnchorIsTheSamePage() {
        page.shown("https://example.test/agenda#today")

        visitFinished("https://example.test/agenda#tomorrow")

        assertFalse(removed)
        assertTrue(scripts.isEmpty())
    }

    @Test
    fun nothingShownMeansNothingToCheck() {
        visitFinished("https://example.test/agenda")

        assertFalse(removed)
        assertTrue(scripts.isEmpty())
    }

    @Test
    fun aRemovedDecorationIsNotCheckedAgain() {
        page.shown("https://example.test/agenda")
        page.removed()

        visitFinished("https://example.test/schedule")

        assertFalse(removed)
        assertTrue(scripts.isEmpty())
    }

    @Test
    fun aWebViewWithoutAUrlDecidesNothing() {
        page.shown("https://example.test/agenda")

        visitFinished(null)

        assertFalse(removed)
    }

    @Test
    fun aConnectFromTheNewPageWhileAskingKeepsTheNewDecoration() {
        page.shown("https://example.test/agenda")

        page.visitFinished(
            pageUrl = { "https://example.test/schedule" },
            evaluate = { _, callback ->
                page.shown("https://example.test/schedule")
                callback("false")
            },
            remove = { removed = true }
        )

        assertFalse(removed)
    }

    @Test
    fun anUnreadableAnswerCountsAsNoElement() {
        page.shown("https://example.test/agenda")

        visitFinished("https://example.test/schedule", answer = "null")

        assertTrue(removed)
    }

    @Test
    fun eachComponentLooksForItsOwnElement() {
        assertEquals(
            """document.querySelector('[data-controller~="bridgekit--segments"]') !== null""",
            ShownPage("bridgekit--segments").script
        )
    }
}
