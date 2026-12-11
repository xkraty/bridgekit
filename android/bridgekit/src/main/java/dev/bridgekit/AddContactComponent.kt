package dev.bridgekit

import android.app.Activity
import android.content.Intent
import android.provider.ContactsContract
import android.provider.ContactsContract.Intents.Insert
import android.util.Log
import androidx.activity.result.contract.ActivityResultContracts
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "add-contact": the contacts app's new-contact screen,
 * filled in from the page, which the person can edit and save. The web
 * half is bridgekit--add-contact (rendered by Bridgekit::AddContact);
 * contract in docs/components/add-contact.md.
 *
 * Web → native:
 *   "add"  { givenName?, familyName?, organization?, jobTitle?, phones?, emails?, url?, note?, address? }
 * Native → web, the reply:
 *   { status: "saved" | "cancelled" | "unavailable" }
 *
 * ContactsContract.Intents.Insert, so the app needs no contacts
 * permission. Up to three phones and three emails (the intent's limit); the
 * URL goes into the note. Contacts apps differ in what they answer: some
 * report a save as cancelled.
 */
class AddContactComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var adding = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "add" -> Messages.decode(NewContactRequest.serializer(), message.jsonData, "add-contact")?.let { add(it, message) }
            else -> Log.w(TAG, "Unknown add-contact event: ${message.event}")
        }
    }

    private fun add(request: NewContactRequest, message: Message) {
        fun answer(status: String) {
            adding = false
            replyWith(message.replacing(jsonData = """{"status":"$status"}"""))
        }
        if (adding) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        adding = true
        val intent = Intent(Insert.ACTION).apply {
            type = ContactsContract.RawContacts.CONTENT_TYPE
            putExtra("finishActivityOnSaveCompleted", true)
            NewContact.extras(request).forEach { (key, value) -> putExtra(key, value) }
        }
        val launched = Results.launch(activity, "add-contact", ActivityResultContracts.StartActivityForResult(), intent) { result ->
            answer(if (result.resultCode == Activity.RESULT_OK) "saved" else "cancelled")
        }
        if (!launched) answer("unavailable")
    }
}

@Serializable
internal data class NewContactRequest(
    val givenName: String? = null,
    val familyName: String? = null,
    val organization: String? = null,
    val jobTitle: String? = null,
    val phones: List<String> = emptyList(),
    val emails: List<String> = emptyList(),
    val url: String? = null,
    val note: String? = null,
    val address: Address? = null
) {
    @Serializable
    data class Address(
        val street: String? = null,
        val city: String? = null,
        val postalCode: String? = null,
        val region: String? = null,
        val country: String? = null
    )
}

internal object NewContact {
    private val PHONES = listOf(Insert.PHONE, Insert.SECONDARY_PHONE, Insert.TERTIARY_PHONE)
    private val EMAILS = listOf(Insert.EMAIL, Insert.SECONDARY_EMAIL, Insert.TERTIARY_EMAIL)

    /** The intent's extras, in order, blanks left out. */
    fun extras(request: NewContactRequest): List<Pair<String, String>> = buildList {
        listOfNotNull(request.givenName.clean(), request.familyName.clean()).joinToString(" ").takeIf { it.isNotEmpty() }
            ?.let { add(Insert.NAME to it) }
        request.organization.clean()?.let { add(Insert.COMPANY to it) }
        request.jobTitle.clean()?.let { add(Insert.JOB_TITLE to it) }
        request.phones.mapNotNull { it.clean() }.zip(PHONES).forEach { (phone, key) -> add(key to phone) }
        request.emails.mapNotNull { it.clean() }.zip(EMAILS).forEach { (email, key) -> add(key to email) }
        request.address?.let { address ->
            val city = listOfNotNull(address.postalCode.clean(), address.city.clean()).joinToString(" ")
            listOfNotNull(address.street.clean(), city.ifEmpty { null }, address.region.clean(), address.country.clean())
                .joinToString("\n").takeIf { it.isNotEmpty() }?.let { add(Insert.POSTAL to it) }
        }
        listOfNotNull(request.note.clean(), request.url.clean()).joinToString("\n").takeIf { it.isNotEmpty() }
            ?.let { add(Insert.NOTES to it) }
    }

    private fun String?.clean(): String? = this?.trim()?.takeIf { it.isNotEmpty() }
}
