package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ConfirmTest {
    @Test
    fun decodesTheShowMessage() {
        val request = ConfirmRequest.decode(
            """{"title":"Delete Rita?","description":"This can't be undone.","confirm":"Delete",""" +
                """"destructive":true,"metadata":{"url":"https://example.test"}}"""
        )

        assertEquals(
            ConfirmRequest("Delete Rita?", description = "This can't be undone.", confirm = "Delete", destructive = true),
            request
        )
    }

    @Test
    fun onlyTheTitleIsNeeded() {
        assertEquals(ConfirmRequest("Are you sure?"), ConfirmRequest.decode("""{"title":"Are you sure?"}"""))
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
