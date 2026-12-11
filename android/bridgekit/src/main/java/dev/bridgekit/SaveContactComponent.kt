package dev.bridgekit

import android.Manifest
import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Email
import android.provider.ContactsContract.CommonDataKinds.Organization
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import android.provider.ContactsContract.Data
import android.provider.ContactsContract.PhoneLookup
import android.provider.ContactsContract.RawContacts
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.core.content.ContextCompat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlin.concurrent.thread

/**
 * The native half of "save-contact": saves a contact to the address book
 * without a screen, unless the phone already has its number, and asks for
 * the permissions that takes. The web half is bridgekit--save-contact
 * (rendered by Bridgekit::SaveContact); contract in
 * docs/components/save-contact.md.
 *
 * Web → native:
 *   "save"  add-contact's contact
 *   "ask"   {}
 * Native → web, the replies:
 *   to "save"  { status: "saved" | "exists" | "denied" | "unavailable" }
 *   to "ask"   { status: "authorized" | "denied" }
 *
 * The app declares READ_CONTACTS (to find the number) and WRITE_CONTACTS.
 * "save" never asks; "ask" asks for both, which Android shows as one
 * prompt, or none for the second once the first was allowed.
 */
class SaveContactComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "save" -> Messages.decode(NewContactRequest.serializer(), message.jsonData, "save-contact")
                ?.let { save(it, message) } ?: answer(message, "unavailable")
            "ask" -> ask(message)
            else -> Log.w(TAG, "Unknown save-contact event: ${message.event}")
        }
    }

    private fun save(request: NewContactRequest, message: Message) {
        val context = bridgeDelegate.destination.fragment.activity?.applicationContext
            ?: return answer(message, "unavailable")
        if (!SavedContact.allowed(context)) return answer(message, "denied")

        thread(name = "bridgekit-save-contact") {
            val status = try {
                SavedContact.save(context.contentResolver, request)
            } catch (error: SecurityException) {
                Log.w(TAG, "Contacts unwritable", error)
                "denied"
            } catch (error: Exception) {
                // RemoteException, OperationApplicationException, or an OEM's provider that throws.
                Log.w(TAG, "Saving the contact failed", error)
                "unavailable"
            }
            Handler(Looper.getMainLooper()).post { answer(message, status) }
        }
    }

    private fun ask(message: Message) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return answer(message, "denied")
        ask(activity, SavedContact.PERMISSIONS.filterNot { SavedContact.granted(activity, it) }) {
            answer(message, if (SavedContact.allowed(activity)) "authorized" else "denied")
        }
    }

    /** One after the other, stopping at a refusal. */
    private fun ask(activity: ComponentActivity, permissions: List<String>, done: () -> Unit) {
        val next = permissions.firstOrNull() ?: return done()
        PermissionPrompt.launch(activity, next, "bridgekit-save-contact") { granted ->
            if (granted == true) ask(activity, permissions.drop(1), done) else done()
        }
    }

    private fun answer(message: Message, status: String) {
        replyWith(message.replacing(jsonData = """{"status":"$status"}"""))
    }
}

internal object SavedContact {
    val PERMISSIONS = listOf(Manifest.permission.READ_CONTACTS, Manifest.permission.WRITE_CONTACTS)

    fun allowed(context: Context): Boolean = PERMISSIONS.all { granted(context, it) }

    fun granted(context: Context, permission: String): Boolean =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    fun save(resolver: ContentResolver, request: NewContactRequest): String {
        val rows = rows(request)
        val phones = rows.filter { it.mimeType == Phone.CONTENT_ITEM_TYPE }.map { it.values.getValue(Phone.NUMBER) as String }
        if (phones.isEmpty()) return "unavailable"
        if (phones.any { has(resolver, it) }) return "exists"

        val operations = arrayListOf(newContact(resolver))
        rows.forEach { row ->
            val insert = ContentProviderOperation.newInsert(Data.CONTENT_URI)
                .withValueBackReference(Data.RAW_CONTACT_ID, 0)
                .withValue(Data.MIMETYPE, row.mimeType)
            row.values.forEach { (column, value) -> insert.withValue(column, value) }
            operations += insert.build()
        }
        resolver.applyBatch(ContactsContract.AUTHORITY, operations)
        return "saved"
    }

    /** In the account the phone saves new contacts to; Android 16 refuses any other when it's a cloud one. */
    private fun newContact(resolver: ContentResolver): ContentProviderOperation {
        val account = if (Build.VERSION.SDK_INT >= 36) {
            RawContacts.DefaultAccount.getDefaultAccountForNewContacts(resolver).account
        } else null
        return ContentProviderOperation.newInsert(RawContacts.CONTENT_URI)
            .withValue(RawContacts.ACCOUNT_TYPE, account?.type)
            .withValue(RawContacts.ACCOUNT_NAME, account?.name)
            .build()
    }

    /** By the number however it's written, as the phone matches an incoming call. */
    private fun has(resolver: ContentResolver, phone: String): Boolean =
        resolver.query(Uri.withAppendedPath(PhoneLookup.CONTENT_FILTER_URI, Uri.encode(phone)),
                       arrayOf(PhoneLookup._ID), null, null, null)?.use { it.count > 0 } ?: false

    /** One row of the contact's data. */
    data class Row(val mimeType: String, val values: Map<String, Any>)

    /** The contact's rows, blanks left out. Notes, web addresses and postal ones aren't saved. */
    fun rows(request: NewContactRequest): List<Row> = buildList {
        val name = mapOf(StructuredName.GIVEN_NAME to request.givenName, StructuredName.FAMILY_NAME to request.familyName).clean()
        if (name.isNotEmpty()) add(Row(StructuredName.CONTENT_ITEM_TYPE, name))
        val work = mapOf(Organization.COMPANY to request.organization, Organization.TITLE to request.jobTitle).clean()
        if (work.isNotEmpty()) add(Row(Organization.CONTENT_ITEM_TYPE, work))
        request.phones.map { it.trim() }.filter { it.isNotEmpty() }.forEach {
            add(Row(Phone.CONTENT_ITEM_TYPE, mapOf(Phone.NUMBER to it, Phone.TYPE to Phone.TYPE_MOBILE)))
        }
        request.emails.map { it.trim() }.filter { it.isNotEmpty() }.forEach {
            add(Row(Email.CONTENT_ITEM_TYPE, mapOf(Email.ADDRESS to it, Email.TYPE to Email.TYPE_WORK)))
        }
    }

    private fun Map<String, String?>.clean(): Map<String, String> =
        mapNotNull { (key, value) -> value?.trim()?.takeIf { it.isNotEmpty() }?.let { key to it } }.toMap()
}
