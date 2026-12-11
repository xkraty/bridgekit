package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ColorTest {
    @Test
    fun hexIsReadAlphaLastAsOnTheWeb() {
        assertEquals(0xFFDD3333.toInt(), Bridgekit.hexColor("d33"))
        assertEquals(0xFF804F9F.toInt(), Bridgekit.hexColor("804F9F"))
        assertEquals(0x80000000.toInt(), Bridgekit.hexColor("00000080"))
    }

    @Test
    fun nothingReadableIsNoColour() {
        assertNull(Bridgekit.hexColor("12"))
        assertNull(Bridgekit.hexColor("zzzzzz"))
    }

    @Test
    fun buttonsCarryTheirColour() {
        assertEquals("#d33", NavButtons.decode("""{"buttons":[{"title":"Delete","color":"#d33"}]}""")!!.buttons[0].color)
        assertEquals("BrandGreen", FabRequest.decode("""{"title":"New","color":"BrandGreen"}""")!!.color)
        assertNull(ToolbarRequest.decode("""{"items":[{"title":"Call"}]}""")!!.items[0].color)
    }
}
