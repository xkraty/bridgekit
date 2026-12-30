package dev.bridgekit

import android.graphics.drawable.Drawable
import android.text.SpannableString
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.view.MenuItem
import androidx.appcompat.widget.Toolbar
import androidx.core.graphics.drawable.DrawableCompat
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "nav-button": native buttons in the toolbar, up to three
 * a side. The web half is bridgekit--nav-button (rendered by
 * Bridgekit::NavButtons); contract in docs/components/nav-button.md.
 *
 * Web → native:
 *   "connect"    { buttons: [{ title, androidIcon?, side: "left" | "right", enabled, selected?,
 *                  items?: [{ title, androidIcon?, destructive? }] }] }
 *   "disconnect" remove the buttons
 * Native → web, as the reply to "connect":
 *   { index }       the tapped button; the web clicks its element
 *   { index, item } a menu button's chosen item; the web clicks the item's element
 *
 * Toolbar menu items in their own group, in the page's order: an icon
 * (tinted like the toolbar's, shown if there's room) with the title as its
 * label, or the title as text (always shown). Android's toolbar has one
 * slot on the left, the navigation icon: a left button with an icon takes
 * it where there is no up arrow (a root screen); otherwise a left button
 * joins the others on the right. A menu button is a sub-menu, which the
 * toolbar opens as a popup from the button, destructive items in the
 * theme's colorError; it never takes the navigation slot. Showing the same buttons twice is a no-op,
 * and they don't outlive the page that sent them (see [ShownPage]).
 */
class NavButtonComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: NavButtons? = null
    private var toolbar: Toolbar? = null
    private var navigationIcon: Drawable? = null
    private val page = ShownPage("bridgekit--nav-button")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> NavButtons.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown nav-button event: ${message.event}")
        }
    }

    private fun show(buttons: NavButtons, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        if (buttons == shown && this.toolbar === toolbar && installed(toolbar)) {
            page.shown(url)
            return
        }
        remove()

        val tint = MaterialColors.getColor(toolbar, androidx.appcompat.R.attr.colorControlNormal)
        val placement = NavButtonPlacement.of(buttons.buttons, hasUpArrow = toolbar.navigationIcon != null) {
            Bridgekit.icon(toolbar.context, it.androidIcon) != null
        }

        placement.navigation?.let { index ->
            val button = buttons.buttons[index]
            val color = Bridgekit.tint(toolbar.context, button.color) ?: tint
            val icon = tinted(Bridgekit.icon(toolbar.context, button.androidIcon), color)
            // A menu item greys itself out; the navigation icon has to be told.
            if (!button.enabled) icon?.alpha = DISABLED_ALPHA
            toolbar.navigationIcon = icon
            // The theme's navigationIconTint, for the back arrow, went over it.
            tinted(icon, color)
            toolbar.navigationContentDescription = button.title
            toolbar.setNavigationOnClickListener { if (button.enabled) reply(index) }
            navigationIcon = icon
        }
        placement.menu.forEachIndexed { order, index ->
            val button = buttons.buttons[index]
            // The one that is on, in the accent colour.
            val color = Bridgekit.tint(toolbar.context, button.color)
                ?: if (button.selected) MaterialColors.getColor(toolbar, androidx.appcompat.R.attr.colorPrimary) else null
            val title: CharSequence = color?.let {
                SpannableString(button.title).apply { setSpan(ForegroundColorSpan(it), 0, length, 0) }
            } ?: button.title
            val item = if (button.isMenu) {
                toolbar.menu.addSubMenu(GROUP, index, ToolbarOrder.navButton(order), title).also { menu ->
                    button.items.forEachIndexed { position, choice ->
                        menu.add(GROUP, position, position, menuTitle(toolbar, choice.title, choice.destructive)).apply {
                            icon = Bridgekit.icon(toolbar.context, choice.androidIcon)
                            setOnMenuItemClickListener {
                                replyTo("connect", NavButtons.choice(index, position))
                                true
                            }
                        }
                    }
                }.item
            } else {
                toolbar.menu.add(GROUP, index, ToolbarOrder.navButton(order), title).apply {
                    setOnMenuItemClickListener {
                        reply(index)
                        true
                    }
                }
            }
            item.apply {
                val icon = tinted(Bridgekit.icon(toolbar.context, button.androidIcon), color ?: tint)
                this.icon = icon
                if (button.selected) {
                    isCheckable = true
                    isChecked = true
                }
                setShowAsAction(if (icon != null) MenuItem.SHOW_AS_ACTION_IF_ROOM else MenuItem.SHOW_AS_ACTION_ALWAYS)
                isEnabled = button.enabled
            }
        }

        this.toolbar = toolbar
        shown = buttons
        page.shown(url)
    }

    private fun installed(toolbar: Toolbar): Boolean {
        val expected = shown?.buttons?.size ?: return false
        val inMenu = (0 until toolbar.menu.size()).count { toolbar.menu.getItem(it).groupId == GROUP }
        val inNavigation = if (navigationIcon != null && toolbar.navigationIcon === navigationIcon) 1 else 0
        return inMenu + inNavigation == expected
    }

    private fun tinted(icon: Drawable?, color: Int): Drawable? =
        icon?.mutate()?.also { DrawableCompat.setTint(it, color) }

    private fun reply(index: Int) {
        replyTo("connect", Picker.selection(index))
    }

    private fun remove() {
        toolbar?.let { toolbar ->
            toolbar.menu.removeGroup(GROUP)
            if (navigationIcon != null && toolbar.navigationIcon === navigationIcon) {
                toolbar.navigationIcon = null
                toolbar.navigationContentDescription = null
                toolbar.setNavigationOnClickListener(null)
            }
        }
        toolbar = null
        navigationIcon = null
        shown = null
        page.removed()
    }

    private companion object {
        /** Apart from any group the app's own menu uses. */
        const val GROUP = 0x0b1d

        /** Material's disabled emphasis, 38 %. */
        const val DISABLED_ALPHA = 97
    }
}

/**
 * Where each button goes: [navigation] is the index of the button that takes
 * the toolbar's navigation slot, if any; [menu] the indexes of the rest, in
 * the toolbar's order.
 */
internal data class NavButtonPlacement(val navigation: Int?, val menu: List<Int>) {
    companion object {
        fun of(buttons: List<NavButtons.Button>, hasUpArrow: Boolean, hasIcon: (NavButtons.Button) -> Boolean): NavButtonPlacement {
            val navigation = if (hasUpArrow) null else buttons.indexOfFirst { it.isLeft && !it.isMenu && hasIcon(it) }.takeIf { it >= 0 }
            val rest = buttons.indices.filter { it != navigation }
            // Left buttons that didn't get the slot come first, so they read
            // before the right ones.
            val menu = rest.filter { buttons[it].isLeft } + rest.filterNot { buttons[it].isLeft }
            return NavButtonPlacement(navigation, menu)
        }
    }
}
