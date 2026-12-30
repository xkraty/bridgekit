package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AutocompleteTest {
    private val rita = AutocompleteOption(value = "7", title = "Rita")

    @Test
    fun readsTheMessages() {
        val request = Messages.decode(AutocompleteRequest.serializer(), """{"title":"Invited by","value":"7"}""", "autocomplete")
        assertEquals(AutocompleteRequest("Invited by", value = "7"), request)

        val results = Messages.decode(AutocompleteResults.serializer(),
            """{"query":"ri","options":[{"value":"7","title":"Rita","image":"https://example.test/a.png","iosIcon":"person","androidIcon":"ic_person"}],"note":"More"}""",
            "autocomplete")!!
        assertEquals("ic_person", results.options.single().androidIcon)
        assertEquals("More", results.note)
    }

    @Test
    fun repliesWithOnlyWhatItHas() {
        assertEquals("""{"status":"typing","query":"ri"}""", AutocompleteReply("typing", query = "ri").toJson())
        assertEquals("""{"status":"picked","value":""}""", AutocompleteReply("picked", value = "").toJson())
        assertEquals("""{"status":"cancelled"}""", AutocompleteReply("cancelled").toJson())
    }

    @Test
    fun reportsTheTextOnceAndDropsOptionsForAnOlderOne() {
        val state = AutocompleteState()
        assertTrue(state.loading)
        assertNull(state.typed(""))
        assertEquals("ri", state.typed("ri"))
        assertNull(state.typed("ri"))

        assertFalse(state.show(AutocompleteResults("r")))
        assertTrue(state.loading)
        assertTrue(state.show(AutocompleteResults("ri", listOf(rita))))
        assertEquals(listOf(rita), state.options)
    }

    @Test
    fun decodesPicturesNoLargerThanNeeded() {
        assertEquals(1, RowPictures.sampleSize(100, 100, 120))
        assertEquals(2, RowPictures.sampleSize(256, 400, 120))
        assertEquals(16, RowPictures.sampleSize(3000, 2000, 120))
        assertEquals(1, RowPictures.sampleSize(0, 0, 0))
    }
}
