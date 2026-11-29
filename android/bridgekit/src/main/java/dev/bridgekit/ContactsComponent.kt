package dev.bridgekit

import android.Manifest
import android.content.ContentResolver
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.Contacts
import android.provider.ContactsContract.DisplayNameSources
import android.util.Log
import java.util.UUID
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlin.concurrent.thread

/**
 * The native half of "contacts": reads the address book for the page, with
 * the person's permission. The web half is bridgekit--contacts (rendered by
 * Bridgekit::Contacts); contract in docs/components/contacts.md.
 *
 * Web → native:
 *   "read"  {}
 *   "more"  {}  the same as "read": Android has no limited access to widen
 * Native → web, as the reply to that message:
 *   { status: "authorized" | "denied", contacts: [{ name, phones }] }
 *
 * READ_CONTACTS is requested here, on the first "read", never earlier; reads
 * that arrive while the prompt is up all get its answer. The
 * app declares it in its manifest (without it Android refuses at once, and
 * the reply is "denied"). After a refusal Android may ask once more; after
 * the second, or "don't ask again", it refuses without a prompt, and every
 * read is "denied" until the person allows it in Settings. Android has no
 * limited access, so "limited" never comes from here.
 *
 * Contacts without a name (Android would show their phone or email as the
 * name) are left out; phones come mobile first, then the rest, each number
 * once; the list is sorted by name as the device sorts it.
 */
class ContactsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var launcher: ActivityResultLauncher<String>? = null

    /** Reads waiting on the permission prompt; all get its answer. */
    private val waiting = mutableListOf<Message>()

    override fun onReceive(message: Message) {
        when (message.event) {
            "read", "more" -> read(message)
            else -> Log.w(TAG, "Unknown contacts event: ${message.event}")
        }
    }

    private fun read(message: Message) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return answer(message, AddressBook.DENIED)
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED) {
            return load(activity.contentResolver, listOf(message))
        }
        waiting += message
        if (launcher != null) return // the prompt is up: this read waits for it too

        // The activity's registry: components are created after the fragment
        // started, when the lifecycle-bound registerForActivityResult refuses.
        // A fresh key each time: message ids restart with every page, and a
        // result parked for an old key (the activity was recreated while the
        // prompt was up) would be handed to a new registration at once.
        var delivered = false
        val registered = activity.activityResultRegistry.register(
            "bridgekit-contacts-${UUID.randomUUID()}",
            ActivityResultContracts.RequestPermission()
        ) { granted ->
            delivered = true
            launcher?.unregister()
            launcher = null
            val messages = waiting.toList()
            waiting.clear()
            if (granted) load(activity.contentResolver, messages) else messages.forEach { answer(it, AddressBook.DENIED) }
        }
        launcher = registered
        if (!delivered) registered.launch(Manifest.permission.READ_CONTACTS)
    }

    /** Off the main thread: an address book can hold thousands of rows. */
    private fun load(resolver: ContentResolver, messages: List<Message>) {
        thread(name = "bridgekit-contacts") {
            val reply = try {
                AddressBook.Reply("authorized", AddressBook.read(resolver))
            } catch (error: SecurityException) {
                Log.w(TAG, "Contacts unreadable", error)
                AddressBook.DENIED
            } catch (error: RuntimeException) {
                // An OEM or work-profile provider that throws: no crash, an
                // empty but honest list.
                Log.w(TAG, "Contacts provider failed", error)
                AddressBook.Reply("authorized")
            }
            Handler(Looper.getMainLooper()).post { messages.forEach { answer(it, reply) } }
        }
    }

    /** Replies to this very message, not the latest "read". */
    private fun answer(message: Message, reply: AddressBook.Reply) {
        replyWith(message.replacing(jsonData = reply.toJson()))
    }
}

internal object AddressBook {
    @Serializable
    data class Reply(val status: String, val contacts: List<Entry> = emptyList()) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    @Serializable
    data class Entry(val name: String, val phones: List<String>)

    /** One contact as the provider has it, before ordering and filtering. */
    data class Row(val id: Long, val name: String?, val nameSource: Int)

    /** [normalized] is the provider's E.164 form, when it has one. */
    data class PhoneRow(val contactId: Long, val number: String?, val type: Int, val normalized: String? = null)

    val DENIED = Reply("denied")

    private val json = Json { encodeDefaults = true }

    /** A display name taken from a phone, an email or nothing isn't a name. */
    fun hasName(row: Row): Boolean =
        row.nameSource >= DisplayNameSources.ORGANIZATION && !row.name.isNullOrBlank()

    /** The page's list, in the rows' order, from the provider's rows. */
    fun entries(rows: List<Row>, phones: List<PhoneRow>): List<Entry> {
        val byContact = phones.groupBy { it.contactId }
        return rows.filter(::hasName).map { row ->
            Entry(row.name!!.trim(), ordered(byContact[row.id].orEmpty()))
        }
    }

    private val MOBILE = setOf(Phone.TYPE_MOBILE, Phone.TYPE_WORK_MOBILE)

    /**
     * Mobile first, then the rest in order, each number once: the same
     * number from two accounts ("+34 600…" and "600…") is one, by the
     * provider's normalised form, else by its digits.
     */
    fun ordered(phones: List<PhoneRow>): List<String> {
        val seen = mutableSetOf<String>()
        return (phones.filter { it.type in MOBILE } + phones.filter { it.type !in MOBILE })
            .mapNotNull { row ->
                val number = row.number?.trim().orEmpty()
                val key = row.normalized?.takeIf { it.isNotBlank() } ?: number.filter { it.isDigit() || it == '+' }
                number.takeIf { key.isNotEmpty() && seen.add(key) }
            }
    }

    fun read(resolver: ContentResolver): List<Entry> {
        val rows = buildList {
            resolver.query(
                Contacts.CONTENT_URI,
                arrayOf(Contacts._ID, Contacts.DISPLAY_NAME_PRIMARY, Contacts.DISPLAY_NAME_SOURCE),
                null, null,
                "${Contacts.SORT_KEY_PRIMARY} ASC"
            )?.use { cursor ->
                while (cursor.moveToNext()) add(Row(cursor.getLong(0), cursor.getString(1), cursor.getInt(2)))
            }
        }
        val phones = buildList {
            resolver.query(
                Phone.CONTENT_URI,
                arrayOf(Phone.CONTACT_ID, Phone.NUMBER, Phone.TYPE, Phone.NORMALIZED_NUMBER),
                null, null,
                "${Phone.IS_SUPER_PRIMARY} DESC, ${Phone.IS_PRIMARY} DESC, ${Phone._ID} ASC"
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    add(PhoneRow(cursor.getLong(0), cursor.getString(1), cursor.getInt(2), cursor.getString(3)))
                }
            }
        }
        return entries(rows, phones)
    }
}
