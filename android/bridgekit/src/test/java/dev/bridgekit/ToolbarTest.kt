package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** toolbar's message and where each item goes. */
class ToolbarTest {
    @Test
    fun decodesAToolbar() {
        val toolbar = ToolbarRequest.decode(
            """{"more":"Más","items":[{"title":"Call","androidIcon":"phone","placement":"bar","enabled":true},""" +
                """{"title":"Cancel","placement":"more","enabled":false,"destructive":true}],"metadata":{"url":"https://example.test"}}"""
        )

        assertEquals("Más", toolbar!!.more)
        assertEquals(ToolbarRequest.Item("Call", androidIcon = "phone"), toolbar.items[0])
        assertEquals(ToolbarRequest.Item("Cancel", placement = "more", enabled = false, destructive = true), toolbar.items[1])
    }

    @Test
    fun decodesALabelButton() {
        val toolbar = ToolbarRequest.decode("""{"items":[{"title":"Move","placement":"primary","label":true},{"title":"Call"}]}""")!!

        assertEquals(true, toolbar.items[0].label)
        assertEquals(false, toolbar.items[1].label)
        // A label alone makes another toolbar, so showing it rebuilds the bar.
        assertNotEquals(ToolbarRequest.Item("Move", label = true), ToolbarRequest.Item("Move"))
    }

    @Test
    fun aToolbarNeedsOnlyItsItems() {
        assertEquals(ToolbarRequest(), ToolbarRequest.decode("""{}"""))
        assertNull(ToolbarRequest.decode("""{"items":[{"placement":"bar"}]}"""))
    }

    @Test
    fun itemsGoToThePillTheMenuAndThePrimaryButton() {
        val items = listOf("bar", "more", "primary", "bar", "more", "primary").map { ToolbarRequest.Item(it, placement = it) }

        assertEquals(ToolbarLayout(bar = listOf(0, 3), more = listOf(1, 4), primary = 2), ToolbarLayout.of(items))
    }

    @Test
    fun anUnknownPlacementIsABarItemAndTheBarTakesThree() {
        val items = listOf("bar", "side", "bar", "bar").map { ToolbarRequest.Item(it, placement = it) }

        assertEquals(ToolbarLayout(bar = listOf(0, 1, 2), more = emptyList(), primary = null), ToolbarLayout.of(items))
    }
}
