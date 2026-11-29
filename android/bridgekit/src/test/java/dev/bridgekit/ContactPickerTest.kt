package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Test

class ContactPickerTest {
    @Test
    fun decodesThePickMessage() {
        assertEquals(
            listOf("name", "phone"),
            ContactRequest.decode("""{"fields":["name","phone"],"metadata":{"url":"x"}}""")?.fields
        )
    }

    @Test
    fun picksAPhoneWhenAPhoneIsAskedFor() {
        assertEquals(ContactKind.PHONE, ContactKind.of(listOf("name", "email", "phone")))
    }

    @Test
    fun picksAnEmailWithoutAPhone() {
        assertEquals(ContactKind.EMAIL, ContactKind.of(listOf("name", "email")))
    }

    @Test
    fun picksAContactForNamesAlone() {
        assertEquals(ContactKind.CONTACT, ContactKind.of(listOf("givenName", "familyName")))
    }

    @Test
    fun repliesWithOnlyTheFieldsAskedFor() {
        val read = PickedContact(name = "Rita Pérez", phone = "+34 600 12 34 56", email = "rita@example.com")

        assertEquals("""{"name":"Rita Pérez","phone":"+34 600 12 34 56"}""", read.only(listOf("name", "phone")).toJson())
    }

    @Test
    fun blankValuesAreLeftOut() {
        assertEquals("{}", PickedContact(name = "  ", phone = "").only(listOf("name", "phone")).toJson())
    }
}
