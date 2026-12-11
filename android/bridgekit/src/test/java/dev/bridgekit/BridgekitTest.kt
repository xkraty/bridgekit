package dev.bridgekit

import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.core.config.Hotwire
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.destinations.HotwireDestination
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BridgekitTest {
    @Test
    fun registersEveryComponentUnderItsWebName() {
        assertEquals(
            listOf(
                "title-menu", "segments", "confirm", "contact-picker", "contacts",
                "toast", "haptic", "menu", "nav-button", "fab", "tab-action", "review", "keyboard", "logo", "lock", "toolbar", "search",
                "share", "theme",
                "push", "permissions", "scan", "sign-in", "verify", "date-picker", "add-contact", "save-contact",
                "document-scan", "location", "maps", "preview", "shortcuts", "app-update"
            ),
            Bridgekit.components.map { it.name }
        )
    }

    @Test
    fun iconNamesBecomeResourceNames() {
        assertEquals("chacho_mark", Bridgekit.resourceName("chacho-mark"))
        assertEquals("person_crop_circle", Bridgekit.resourceName("person.crop.circle"))
        assertEquals("person", Bridgekit.resourceName(" Person "))
        assertNull(Bridgekit.resourceName(""))
        assertNull(Bridgekit.resourceName(null))
    }

    // Never run: it only has to compile, proving the README's one-line
    // registration type-checks next to an app's own component.
    @Suppress("unused")
    private fun registrationCompiles() {
        Hotwire.registerBridgeComponents(
            *Bridgekit.components.toTypedArray(),
            BridgeComponentFactory("authentication", ::AppComponent)
        )
    }

    private class AppComponent(name: String, delegate: BridgeDelegate<HotwireDestination>) :
        BridgeComponent<HotwireDestination>(name, delegate) {
        override fun onReceive(message: Message) = Unit
    }
}
