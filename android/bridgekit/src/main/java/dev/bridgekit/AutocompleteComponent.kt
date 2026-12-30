package dev.bridgekit

import android.util.Log
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.lang.ref.WeakReference
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "autocomplete": a form field that picks one of many
 * opens a bottom sheet with a search field and a list ([AutocompleteSheet]).
 * The web half is bridgekit--autocomplete (rendered by
 * Bridgekit::Autocomplete); contract in docs/components/autocomplete.md.
 *
 * Web → native:
 *   "open"     { title, placeholder?, value }
 *   "results"  { query, options: [{ value, title, subtitle?, image?, initials?, color?, androidIcon? }], note? }
 *   "close"    the page went away under the sheet
 * Native → web, as replies to "open":
 *   { status: "typing", query } | { status: "picked", value } | { status: "cancelled" }
 *
 * The page does the searching, with its own session: this reports the text
 * and draws what comes back, unless the text has changed since. Back closes
 * the sheet and leaves the form under it alone.
 */
class AutocompleteComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var sheet: WeakReference<AutocompleteSheet>? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "open" -> Messages.decode(AutocompleteRequest.serializer(), message.jsonData, "autocomplete")?.let { open(it, message) }
            "results" -> Messages.decode(AutocompleteResults.serializer(), message.jsonData, "autocomplete")?.let { sheet?.get()?.show(it) }
            "close" -> sheet?.get()?.finish(AutocompleteReply("cancelled"))
            else -> Log.w(TAG, "Unknown autocomplete event: ${message.event}")
        }
    }

    private fun open(request: AutocompleteRequest, message: Message) {
        val fragment = bridgeDelegate.destination.fragment
        if (sheet?.get()?.isOpen == true || !fragment.isAdded || fragment.childFragmentManager.isStateSaved) return
        val sheet = AutocompleteSheet()
        sheet.setup(request) { reply -> replyWith(message.replacing(jsonData = reply.toJson())) }
        this.sheet = WeakReference(sheet)
        sheet.show(fragment.childFragmentManager, "bridgekit-autocomplete")
    }
}

@Serializable
internal data class AutocompleteRequest(
    val title: String,
    val placeholder: String? = null,
    val value: String = ""
)

@Serializable
internal data class AutocompleteOption(
    val value: String,
    val title: String,
    val subtitle: String? = null,
    val image: String? = null,
    val initials: String? = null,
    val color: String? = null,
    val androidIcon: String? = null
)

@Serializable
internal data class AutocompleteResults(
    val query: String,
    val options: List<AutocompleteOption> = emptyList(),
    val note: String? = null
)

@Serializable
internal data class AutocompleteReply(val status: String, val query: String? = null, val value: String? = null) {
    fun toJson(): String = json.encodeToString(serializer(), this)

    private companion object {
        val json = Json { explicitNulls = false }
    }
}

/** What the sheet knows, apart from its views so it can be tested on the JVM. */
internal class AutocompleteState {
    var results: AutocompleteResults? = null
        private set
    private var query = ""

    val loading: Boolean get() = results == null
    val options: List<AutocompleteOption> get() = results?.options.orEmpty()

    /** The text to report to the page, or null when it already knows it. */
    fun typed(text: String): String? {
        if (text == query) return null
        query = text
        return text
    }

    /** Takes the page's answer, unless the text has moved on from it. */
    fun show(results: AutocompleteResults): Boolean {
        if (results.query != query) return false
        this.results = results
        return true
    }
}
