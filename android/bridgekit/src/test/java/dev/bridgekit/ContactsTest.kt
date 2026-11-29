package dev.bridgekit

import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.DisplayNameSources
import dev.bridgekit.AddressBook.PhoneRow
import dev.bridgekit.AddressBook.Row
import org.junit.Assert.assertEquals
import org.junit.Test

class ContactsTest {
    private val named = DisplayNameSources.STRUCTURED_NAME

    @Test
    fun aContactIsItsNameAndItsPhonesMobileFirst() {
        val entries = AddressBook.entries(
            listOf(Row(1, "Pepe Ruiz", named)),
            listOf(PhoneRow(1, "928 12 34 56", Phone.TYPE_HOME), PhoneRow(1, "+34 600 999 888", Phone.TYPE_MOBILE))
        )

        assertEquals(listOf(AddressBook.Entry("Pepe Ruiz", listOf("+34 600 999 888", "928 12 34 56"))), entries)
    }

    @Test
    fun aNumberTwiceIsListedOnce() {
        assertEquals(
            listOf("600 111 222"),
            AddressBook.ordered(listOf(PhoneRow(1, "600 111 222", Phone.TYPE_MOBILE), PhoneRow(1, "600-111-222", Phone.TYPE_HOME)))
        )
    }

    @Test
    fun theSameNumberFromTwoAccountsIsOne() {
        assertEquals(
            listOf("+34 600 111 222", "928 00 00 00"),
            AddressBook.ordered(listOf(
                PhoneRow(1, "+34 600 111 222", Phone.TYPE_MOBILE, "+34600111222"),
                PhoneRow(1, "600 111 222", Phone.TYPE_MOBILE, "+34600111222"),
                PhoneRow(1, "928 00 00 00", Phone.TYPE_HOME, "+34928000000")
            ))
        )
    }

    @Test
    fun aWorkMobileIsAMobile() {
        assertEquals(
            listOf("600 999 888", "928 00 00 00"),
            AddressBook.ordered(listOf(PhoneRow(1, "928 00 00 00", Phone.TYPE_HOME), PhoneRow(1, "600 999 888", Phone.TYPE_WORK_MOBILE)))
        )
    }

    @Test
    fun aContactWithoutAPhoneStaysWithNone() {
        assertEquals(listOf(AddressBook.Entry("Marta", emptyList())), AddressBook.entries(listOf(Row(2, "Marta", named)), emptyList()))
    }

    @Test
    fun aNameTakenFromAPhoneOrAnEmailIsNoName() {
        val rows = listOf(
            Row(1, "600 000 000", DisplayNameSources.PHONE),
            Row(2, "ana@example.com", DisplayNameSources.EMAIL),
            Row(3, null, DisplayNameSources.UNDEFINED),
            Row(4, "Peluquería Lola", DisplayNameSources.ORGANIZATION),
            Row(5, "Ana", named)
        )

        assertEquals(listOf("Peluquería Lola", "Ana"), AddressBook.entries(rows, emptyList()).map { it.name })
    }

    @Test
    fun keepsTheProvidersOrder() {
        val rows = listOf(Row(9, "Ana", named), Row(3, "Zoe", named))

        assertEquals(listOf("Ana", "Zoe"), AddressBook.entries(rows, emptyList()).map { it.name })
    }

    @Test
    fun theReplyIsTheContract() {
        assertEquals(
            """{"status":"authorized","contacts":[{"name":"Ana","phones":["600"]}]}""",
            AddressBook.Reply("authorized", listOf(AddressBook.Entry("Ana", listOf("600")))).toJson()
        )
        assertEquals("""{"status":"denied","contacts":[]}""", AddressBook.DENIED.toJson())
    }
}
