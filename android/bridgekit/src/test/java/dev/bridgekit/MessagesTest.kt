package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MessagesTest {
    @Test
    fun decodesAToast() {
        val toast = ToastRequest.decode("""{"message":"Booking saved","style":"error","duration":6,"metadata":{"url":"https://example.test"}}""")

        assertEquals(ToastRequest("Booking saved", style = "error", duration = 6.0), toast)
        assertTrue(toast!!.isError)
        assertEquals(6000, toast.durationMillis)
    }

    @Test
    fun aToastNeedsOnlyItsMessageAndLastsOneToTenSeconds() {
        assertEquals(4000, ToastRequest.decode("""{"message":"Saved"}""")!!.durationMillis)
        assertEquals(10_000, ToastRequest.decode("""{"message":"Saved","duration":60}""")!!.durationMillis)
        assertEquals(1000, ToastRequest.decode("""{"message":"Saved","duration":0}""")!!.durationMillis)
        assertFalse(ToastRequest.decode("""{"message":"Saved","style":"loud"}""")!!.isError)
        assertNull(ToastRequest.decode("""{"style":"error"}"""))
    }

    @Test
    fun decodesAHaptic() {
        assertEquals(HapticRequest("error"), HapticRequest.decode("""{"type":"error"}"""))
        assertEquals(HapticRequest("success"), HapticRequest.decode("{}"))
    }

    @Test
    fun decodesAMenu() {
        val menu = MenuRequest.decode(
            """{"title":"10:30 Haircut","cancel":null,"items":[{"title":"Move","androidIcon":"calendar","selected":false},""" +
                """{"title":"Cancel booking","selected":false,"destructive":true}],""" +
                """"rect":{"x":300,"y":120.5,"width":44,"height":32},"scroll":{"x":0,"y":400}}"""
        )!!

        assertEquals("10:30 Haircut", menu.title)
        assertEquals(listOf("Move", "Cancel booking"), menu.items.map { it.title })
        assertTrue(menu.items[1].destructive)
        assertEquals(MenuRequest.Box(300f, 120.5f, 44f, 32f), menu.rect)
    }

    @Test
    fun decodesNavButtons() {
        val buttons = NavButtons.decode(
            """{"buttons":[{"title":"Cancel","side":"left","enabled":true},{"title":"Save","enabled":false},{"title":"New","androidIcon":"add"}]}"""
        )!!.buttons

        assertEquals(listOf(true, false, false), buttons.map { it.isLeft })
        assertEquals(listOf(true, false, true), buttons.map { it.enabled })
        assertEquals("add", buttons[2].androidIcon)
        assertFalse(buttons[0].isMenu)
    }

    @Test
    fun decodesAMenuNavButtonAndItsChoice() {
        val button = NavButtons.decode(
            """{"buttons":[{"title":"Actions","androidIcon":"bridgekit_more_vert","items":[{"title":"Share","androidIcon":"share"},{"title":"Delete","destructive":true}]}]}"""
        )!!.buttons.single()

        assertTrue(button.isMenu)
        assertEquals(listOf("Share", "Delete"), button.items.map { it.title })
        assertEquals(listOf(false, true), button.items.map { it.destructive })
        assertEquals("""{"index":2,"item":1}""", NavButtons.choice(2, 1))
    }

    @Test
    fun decodesALogoAndPicksTheImageForTheTheme() {
        val logo = LogoRequest.decode("""{"light":"https://example.test/logo.png","dark":"https://example.test/logo-dark.png","label":"Example"}""")!!

        assertEquals("https://example.test/logo.png", logo.url(dark = false))
        assertEquals("https://example.test/logo-dark.png", logo.url(dark = true))
        assertEquals("Example", logo.label)
        assertEquals("https://example.test/logo.png", LogoRequest.decode("""{"light":"https://example.test/logo.png"}""")!!.url(dark = true))
        assertNull(LogoRequest.decode("""{"dark":"https://example.test/logo-dark.png"}"""))
    }

    @Test
    fun decodesAFab() {
        assertEquals(FabRequest("New booking", androidIcon = "add", extended = true),
                     FabRequest.decode("""{"title":"New booking","androidIcon":"add","extended":true}"""))
        assertEquals(FabRequest("New"), FabRequest.decode("""{"title":"New"}"""))
    }
}
