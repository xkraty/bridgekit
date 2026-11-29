package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PickerTest {
    @Test
    fun decodesTheConnectMessage() {
        val picker = Picker.decode(
            """{"title":"Rita","items":[{"title":"Todos","selected":false},""" +
                """{"title":"Rita","iosIcon":"person","androidIcon":"person","selected":true},""" +
                """{"title":"Salir","destructive":true}]}"""
        )

        assertEquals("Rita", picker?.title)
        assertEquals(
            listOf(
                Picker.Item("Todos"),
                Picker.Item("Rita", androidIcon = "person", selected = true),
                Picker.Item("Salir", destructive = true)
            ),
            picker?.items
        )
    }

    @Test
    fun aNullTitleKeepsTheScreensOwn() {
        assertNull(Picker.decode("""{"title":null,"items":[{"title":"Todos"}]}""")?.title)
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
}
