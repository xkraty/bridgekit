package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ConfirmTest {
    @Test
    fun decodesTheShowMessage() {
        val request = ConfirmRequest.decode(
            """{"title":"¿Borrar a Rita?","description":"No se puede deshacer.","confirm":"Borrar",""" +
                """"destructive":true,"metadata":{"url":"https://example.test"}}"""
        )

        assertEquals(
            ConfirmRequest("¿Borrar a Rita?", description = "No se puede deshacer.", confirm = "Borrar", destructive = true),
            request
        )
    }

    @Test
    fun onlyTheTitleIsNeeded() {
        assertEquals(ConfirmRequest("¿Seguro?"), ConfirmRequest.decode("""{"title":"¿Seguro?"}"""))
    }

    @Test
    fun anUnreadableMessageIsDropped() {
        assertNull(ConfirmRequest.decode("""{"description":"no title"}"""))
    }

    @Test
    fun answersYesOrNo() {
        assertEquals("""{"confirmed":true}""", ConfirmRequest.answer(true))
        assertEquals("""{"confirmed":false}""", ConfirmRequest.answer(false))
    }
}
