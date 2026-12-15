package dev.bridgekit

import android.util.Log
import android.view.MenuItem
import android.view.inputmethod.EditorInfo
import androidx.appcompat.content.res.AppCompatResources
import androidx.appcompat.widget.SearchView
import androidx.appcompat.widget.Toolbar
import androidx.core.graphics.drawable.DrawableCompat
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "search": a search action in the toolbar that opens
 * a SearchView and drives the page's own search form. The web half is
 * bridgekit--search (rendered by Bridgekit::Search); contract in
 * docs/components/search.md.
 *
 * Web → native:
 *   "connect"    { query, placeholder? }  the form field's value and placeholder
 *   "disconnect" remove the action
 * Native → web, as the reply to "connect":
 *   { query, submit? }  the field's text whenever it changes (typing, the
 *               clear button, closing it); submit: true on the keyboard's Search
 *
 * A collapsible toolbar action, open from the start when the page already
 * has a query; closing it clears the search. It doesn't outlive the page
 * that asked for it (see [ShownPage]).
 */
class SearchComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var toolbar: Toolbar? = null
    private var message: Message? = null
    private var lastSent: String? = null
    /** Set while the page writes the field, so that isn't sent back. */
    private var applying = false
    private val page = ShownPage("bridgekit--search")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> Messages.decode(SearchRequest.serializer(), message.jsonData, "search")?.let { show(it, message) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown search event: ${message.event}")
        }
    }

    private fun show(request: SearchRequest, message: Message) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        this.message = message
        lastSent = request.query
        val existing = toolbar.menu.findItem(ITEM)
        val item = if (existing != null && this.toolbar === toolbar) existing else add(toolbar)
        this.toolbar = toolbar
        val view = item.actionView as? SearchView ?: return

        applying = true
        view.queryHint = request.placeholder ?: toolbar.context.getString(R.string.bridgekit_search)
        if (request.query.isNotEmpty()) item.expandActionView()
        view.setQuery(request.query, false)
        applying = false
        page.shown(message.metadata?.url)
    }

    private fun add(toolbar: Toolbar): MenuItem {
        toolbar.menu.removeGroup(GROUP)
        val context = toolbar.context
        val tint = Bridgekit.tint(context, null) ?: MaterialColors.getColor(toolbar, androidx.appcompat.R.attr.colorControlNormal)
        val view = SearchView(context).apply {
            imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            maxWidth = Int.MAX_VALUE
            setOnQueryTextListener(object : SearchView.OnQueryTextListener {
                override fun onQueryTextChange(newText: String): Boolean {
                    send(newText, submit = false)
                    return true
                }

                override fun onQueryTextSubmit(query: String): Boolean {
                    send(query, submit = true)
                    clearFocus()
                    return true
                }
            })
        }
        return toolbar.menu.add(GROUP, ITEM, ToolbarOrder.SEARCH, context.getString(R.string.bridgekit_search)).apply {
            icon = AppCompatResources.getDrawable(context, R.drawable.bridgekit_search)?.mutate()?.also { DrawableCompat.setTint(it, tint) }
            setShowAsAction(MenuItem.SHOW_AS_ACTION_ALWAYS or MenuItem.SHOW_AS_ACTION_COLLAPSE_ACTION_VIEW)
            actionView = view
            setOnActionExpandListener(object : MenuItem.OnActionExpandListener {
                override fun onMenuItemActionExpand(item: MenuItem) = true

                // Closing the field clears the search, as iOS's Cancel does.
                override fun onMenuItemActionCollapse(item: MenuItem): Boolean {
                    send("", submit = false)
                    return true
                }
            })
        }
    }

    private fun send(query: String, submit: Boolean) {
        if (applying) return
        val message = message ?: return
        if (!submit && query == lastSent) return
        lastSent = query
        replyWith(message.replacing(jsonData = Search.reply(query, submit)))
    }

    private fun remove() {
        toolbar?.menu?.findItem(ITEM)?.collapseActionView()
        toolbar?.menu?.removeGroup(GROUP)
        toolbar = null
        message = null
        page.removed()
    }

    private companion object {
        /** Apart from nav-button's, share's and the app's own. */
        const val GROUP = 0x5ea4
        const val ITEM = 0x5ea4
    }
}

@Serializable
internal data class SearchRequest(val query: String = "", val placeholder: String? = null)

internal object Search {
    @Serializable
    private data class Reply(val query: String, val submit: Boolean? = null)

    private val json = Json { explicitNulls = false }

    fun reply(query: String, submit: Boolean): String = json.encodeToString(Reply.serializer(), Reply(query, if (submit) true else null))
}
