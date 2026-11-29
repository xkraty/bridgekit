package dev.bridgekit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Email
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import android.provider.ContactsContract.Contacts
import android.provider.ContactsContract.Data
import android.util.Log
import java.util.UUID
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "contact-picker": a web button opens the system
 * contact picker, and the contact picked fills the form. The web half is
 * bridgekit--contact-picker (rendered by Bridgekit::ContactPicker);
 * contract in docs/components/contact-picker.md.
 *
 * Web → native:
 *   "pick"  { fields: ["name", "givenName", "familyName", "phone", "email"] }
 * Native → web, as the reply to that "pick" message (none on cancel):
 *   { name?, givenName?, familyName?, phone?, email? }  only the fields asked for
 *
 * ACTION_PICK, so the app needs no READ_CONTACTS: the picker grants a
 * temporary read of the one row picked. Which row depends on the fields:
 * with a phone asked for, the person picks a phone number (the picker lists
 * each number of each contact, so "which one" is asked there); else, with an
 * email, an email address; else a contact. That row carries the contact's
 * display name too. Anything beyond it (the email when a phone was picked,
 * the given and family names) needs READ_CONTACTS: read only when the app
 * already holds it, otherwise left out.
 */
class ContactPickerComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var launcher: ActivityResultLauncher<Intent>? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "pick" -> ContactRequest.decode(message.jsonData)?.let { pick(it, message) }
            else -> Log.w(TAG, "Unknown contact-picker event: ${message.event}")
        }
    }

    private fun pick(request: ContactRequest, message: Message) {
        if (launcher != null) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val kind = ContactKind.of(request.fields)

        // The activity's registry, not the fragment's registerForActivityResult:
        // components are created after the fragment started, when the
        // lifecycle-bound one refuses to register. A fresh key each time:
        // message ids restart with every page, and a result parked for an
        // old key (the activity was recreated while the picker was up) would
        // be handed to a new registration at once, stale.
        var delivered = false
        val registered = activity.activityResultRegistry.register(
            "bridgekit-contact-picker-${UUID.randomUUID()}",
            ActivityResultContracts.StartActivityForResult()
        ) { result ->
            delivered = true
            finish()
            val uri = result.data?.data
            if (result.resultCode != Activity.RESULT_OK || uri == null) return@register
            val contact = try {
                ContactReader(activity.contentResolver).read(uri, kind, request.fields)
            } catch (error: RuntimeException) {
                // A picker that returned no read grant, a provider that threw.
                Log.w(TAG, "Picked contact unreadable: $uri", error)
                return@register
            }
            replyWith(message.replacing(jsonData = contact.toJson()))
        }
        launcher = registered
        if (delivered) return

        try {
            registered.launch(Intent(Intent.ACTION_PICK, kind.uri))
        } catch (error: ActivityNotFoundException) {
            Log.w(TAG, "No contact picker on this device", error)
            finish()
        }
    }

    private fun finish() {
        launcher?.unregister()
        launcher = null
    }
}

/** What the person picks in the system picker, from the fields asked for. */
internal enum class ContactKind {
    PHONE, EMAIL, CONTACT;

    /** What ACTION_PICK lists (read when launching: it's an Android stub on the JVM). */
    val uri: Uri
        get() = when (this) {
            PHONE -> Phone.CONTENT_URI
            EMAIL -> Email.CONTENT_URI
            CONTACT -> Contacts.CONTENT_URI
        }

    companion object {
        fun of(fields: List<String>): ContactKind = when {
            "phone" in fields -> PHONE
            "email" in fields -> EMAIL
            else -> CONTACT
        }
    }
}

@Serializable
internal data class ContactRequest(val fields: List<String> = emptyList()) {
    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(jsonData: String): ContactRequest? = try {
            json.decodeFromString(serializer(), jsonData)
        } catch (error: IllegalArgumentException) {
            Log.w(TAG, "Unreadable contact-picker message: $jsonData", error)
            null
        }
    }
}

/** The reply. Only the fields asked for with a value; nulls are left out. */
@Serializable
internal data class PickedContact(
    val name: String? = null,
    val givenName: String? = null,
    val familyName: String? = null,
    val phone: String? = null,
    val email: String? = null
) {
    fun only(fields: List<String>) = PickedContact(
        name = name.takeIf { "name" in fields }.nonEmpty(),
        givenName = givenName.takeIf { "givenName" in fields }.nonEmpty(),
        familyName = familyName.takeIf { "familyName" in fields }.nonEmpty(),
        phone = phone.takeIf { "phone" in fields }.nonEmpty(),
        email = email.takeIf { "email" in fields }.nonEmpty()
    )

    fun toJson(): String = json.encodeToString(serializer(), this)

    private companion object {
        val json = Json { explicitNulls = false }

        fun String?.nonEmpty(): String? = this?.trim()?.takeIf { it.isNotEmpty() }
    }
}

/** Reads the picked row, and what else the app is allowed to read. */
private class ContactReader(private val resolver: ContentResolver) {
    fun read(uri: Uri, kind: ContactKind, fields: List<String>): PickedContact {
        var contact = PickedContact()
        var contactId: Long? = null

        val columns = when (kind) {
            ContactKind.CONTACT -> arrayOf(Contacts._ID, Contacts.DISPLAY_NAME)
            else -> arrayOf(Data.CONTACT_ID, Data.DISPLAY_NAME, Data.DATA1)
        }
        resolver.query(uri, columns, null, null, null)?.use { row ->
            if (!row.moveToFirst()) return PickedContact()
            contactId = row.getLong(0)
            contact = when (kind) {
                ContactKind.PHONE -> contact.copy(name = row.getString(1), phone = row.getString(2))
                ContactKind.EMAIL -> contact.copy(name = row.getString(1), email = row.getString(2))
                ContactKind.CONTACT -> contact.copy(name = row.getString(1))
            }
        }

        contactId?.let { contact = withMore(contact, it, fields) }
        return contact.only(fields)
    }

    /** The rest of the contact, when the app holds READ_CONTACTS. */
    private fun withMore(contact: PickedContact, contactId: Long, fields: List<String>): PickedContact {
        var more = contact
        val wanted = buildList {
            if ("givenName" in fields || "familyName" in fields) add(StructuredName.CONTENT_ITEM_TYPE)
            if ("phone" in fields && contact.phone == null) add(Phone.CONTENT_ITEM_TYPE)
            if ("email" in fields && contact.email == null) add(Email.CONTENT_ITEM_TYPE)
        }
        if (wanted.isEmpty()) return contact

        try {
            resolver.query(
                Data.CONTENT_URI,
                arrayOf(Data.MIMETYPE, Data.DATA1, Data.DATA2, Data.DATA3, Data.IS_PRIMARY),
                "${Data.CONTACT_ID} = ? AND ${Data.MIMETYPE} IN (${wanted.joinToString { "?" }})",
                arrayOf(contactId.toString(), *wanted.toTypedArray()),
                "${Data.IS_PRIMARY} DESC"
            )?.use { rows ->
                while (rows.moveToNext()) {
                    more = when (rows.getString(0)) {
                        StructuredName.CONTENT_ITEM_TYPE -> more.copy(
                            givenName = more.givenName ?: rows.getString(2),
                            familyName = more.familyName ?: rows.getString(3)
                        )
                        Phone.CONTENT_ITEM_TYPE -> more.copy(phone = more.phone ?: rows.getString(1))
                        Email.CONTENT_ITEM_TYPE -> more.copy(email = more.email ?: rows.getString(1))
                        else -> more
                    }
                }
            }
        } catch (_: SecurityException) {
            // No READ_CONTACTS: the picked row is all there is.
        }
        return more
    }
}
