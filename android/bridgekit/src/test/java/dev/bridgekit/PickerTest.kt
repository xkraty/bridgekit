package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PickerTest {
    @Test
    fun decodesTheConnectMessage() {
        val picker = Picker.decode(
            """{"title":"Rita","items":[{"title":"Everyone","selected":false},""" +
                """{"title":"Rita","iosIcon":"person","androidIcon":"person","selected":true},""" +
                """{"title":"Sign out","destructive":true}]}"""
        )

        assertEquals("Rita", picker?.title)
        assertEquals(
            listOf(
                Picker.Item("Everyone"),
                Picker.Item("Rita", androidIcon = "person", selected = true),
                Picker.Item("Sign out", destructive = true)
            ),
            picker?.items
        )
    }

    @Test
    fun aNullTitleKeepsTheScreensOwn() {
        assertNull(Picker.decode("""{"title":null,"items":[{"title":"Everyone"}]}""")?.title)
    }

    @Test
    fun placementLeadingPutsTheMenuOnTheLeadingSide() {
        val picker = Picker.decode("""{"title":"Rita","placement":"leading","items":[{"title":"Rita"}]}""")

        assertTrue(picker!!.leading)
    }

    @Test
    fun aMissingOrUnknownPlacementIsCentred() {
        assertFalse(Picker.decode("""{"title":"Rita","items":[{"title":"Rita"}]}""")!!.leading)
        assertFalse(Picker.decode("""{"title":"Rita","placement":"center","items":[{"title":"Rita"}]}""")!!.leading)
        assertFalse(Picker.decode("""{"title":"Rita","placement":"trailing","items":[{"title":"Rita"}]}""")!!.leading)
    }

    @Test
    fun anUnreadableMessageIsDropped() {
        assertNull(Picker.decode("""{"items":[{"selected":true}]}"""))
        assertNull(Picker.decode("not json"))
    }

    @Test
    fun repliesWithTheIndex() {
        assertEquals("""{"index":2}""", Picker.selection(2))
    }

    @Test
    fun segmentsShowsAtMostThree() {
        val items = (0 until 5).map { Picker.Item("S$it") }

        assertEquals(listOf("S0", "S1", "S2"), Segments.visible(items).map { it.title })
    }

    @Test
    fun segmentsBarShowsAtMostFive() {
        val items = (0 until 7).map { Picker.Item("S$it") }

        assertEquals(5, SegmentsBar.visible(items).size)
    }

    @Test
    fun segmentsBarKeepsItsTabsWhenOnlyTheSelectionChanges() {
        val one = Picker("Contact", listOf(Picker.Item("Profile", selected = true), Picker.Item("History")))
        val other = Picker("Contact", listOf(Picker.Item("Profile"), Picker.Item("History", selected = true)))

        assertTrue(SegmentsBar.sameSegments(one, other))
        assertFalse(SegmentsBar.sameSegments(one, Picker("Contact", listOf(Picker.Item("Profile")))))
        assertEquals(1, SegmentsBar.selectedIndex(other))
        assertEquals(-1, SegmentsBar.selectedIndex(Picker("Contact", listOf(Picker.Item("Profile")))))
    }
}
