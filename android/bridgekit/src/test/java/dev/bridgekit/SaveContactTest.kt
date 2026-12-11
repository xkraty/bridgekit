package dev.bridgekit

import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import org.junit.Assert.assertEquals
import org.junit.Test

class SaveContactTest {
    @Test
    fun aContactIsItsNameAndItsPhoneRows() {
        val rows = SavedContact.rows(NewContactRequest(givenName = " Rita ", familyName = "", phones = listOf("+34600123456", " ")))

        assertEquals(
            listOf(
                SavedContact.Row(StructuredName.CONTENT_ITEM_TYPE, mapOf(StructuredName.GIVEN_NAME to "Rita")),
                SavedContact.Row(Phone.CONTENT_ITEM_TYPE, mapOf(Phone.NUMBER to "+34600123456", Phone.TYPE to Phone.TYPE_MOBILE))
            ),
            rows
        )
    }

    @Test
    fun nothingToSaveIsNoRows() {
        assertEquals(emptyList<SavedContact.Row>(), SavedContact.rows(NewContactRequest(note = "Hi")))
    }
}
