package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class StripeLinkTest {
    @Test
    fun readsTheOpenMessage() {
        val request = Messages.decode(StripeLinkRequest.serializer(), """{"url":"https://connect.stripe.com/setup/e/x","callbackScheme":"myapp","extra":1}""", "stripe-link")
        assertEquals("https://connect.stripe.com/setup/e/x", request?.url)
        assertEquals("myapp", request?.callbackScheme)
        assertNull(Messages.decode(StripeLinkRequest.serializer(), """{"callbackScheme":"myapp"}""", "stripe-link"))
    }

    @Test
    fun repliesWithTheStatus() {
        assertEquals("""{"status":"returned"}""", StripeLink.reply("returned").replace(",\"error\":null", ""))
        assertEquals("""{"status":"failed","error":"no \"browser\""}""", StripeLink.reply("failed", "no \"browser\""))
    }
}
