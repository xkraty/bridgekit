package dev.bridgekit

import android.content.res.ColorStateList
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.Space
import androidx.appcompat.content.res.AppCompatResources
import androidx.appcompat.widget.PopupMenu
import androidx.appcompat.widget.TooltipCompat
import androidx.core.graphics.drawable.DrawableCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import androidx.core.view.updatePadding
import com.google.android.material.button.MaterialButton
import com.google.android.material.card.MaterialCardView
import com.google.android.material.color.MaterialColors
import com.google.android.material.floatingactionbutton.ExtendedFloatingActionButton
import com.google.android.material.floatingactionbutton.FloatingActionButton
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The native half of "toolbar": native buttons in a bar along the bottom of
 * the screen. The web half is bridgekit--toolbar (rendered by
 * Bridgekit::Toolbar); contract in docs/components/toolbar.md.
 *
 * Web → native:
 *   "connect"    { more, items: [{ title, androidIcon?, placement: "bar" | "primary" | "more", enabled, label?, destructive? }] }
 *   "disconnect" remove the toolbar
 * Native → web, as the reply to "connect":
 *   { index }    the tapped item; the web clicks its element
 *
 * A floating toolbar at the bottom of the screen's HotwireView, which ends
 * above the bottom navigation: a pill of icon buttons at the start (the bar
 * items, then a "more" button opening a PopupMenu of the more items), and
 * the primary item as a FloatingActionButton at the end. The web view's
 * container is padded by the bar's height, so the page's end isn't hidden
 * under it. Icons are tinted like the surface's text, and the title is each
 * button's label and long-press tooltip. A label button is a Material text
 * button (icon and title) in the pill, or an ExtendedFloatingActionButton
 * with its title for the primary. It hides while the keyboard is up.
 * Needs a Material Components (or Material 3) app theme. Showing the same
 * items twice is a no-op, and the bar doesn't outlive the page that sent it
 * (see [ShownPage]).
 */
class ToolbarComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: ToolbarRequest? = null
    private var bar: View? = null
    private var padded: View? = null
    private var originalPadding = 0
    private var popup: PopupMenu? = null
    private val page = ShownPage("bridgekit--toolbar")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> ToolbarRequest.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown toolbar event: ${message.event}")
        }
    }

    private fun show(request: ToolbarRequest, url: String?) {
        val host = bridgeDelegate.destination.hotwireView() ?: return
        if (request == shown && bar?.parent === host) {
            page.shown(url)
            return
        }
        remove()

        val layout = ToolbarLayout.of(request.items)
        val context = host.context
        val density = context.resources.displayMetrics.density
        fun px(dp: Int) = (dp * density).roundToInt()
        val tint = MaterialColors.getColor(host, com.google.android.material.R.attr.colorOnSurface)

        val row = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        if (layout.bar.isNotEmpty() || layout.more.isNotEmpty()) {
            val buttons = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                updatePadding(left = px(PILL_PADDING_DP), right = px(PILL_PADDING_DP))
            }
            layout.bar.forEach { index ->
                val item = request.items[index]
                val icon = Bridgekit.icon(context, item.androidIcon)
                val color = Bridgekit.tint(context, item.color) ?: tint
                if (item.label) {
                    buttons.addView(labelButton(host, item.title, icon, color, item.enabled) { reply(index) },
                        LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, px(BUTTON_DP)))
                } else {
                    buttons.addView(iconButton(host, item.title, icon, color, item.enabled) { reply(index) },
                        LinearLayout.LayoutParams(px(BUTTON_DP), px(BUTTON_DP)))
                }
            }
            if (layout.more.isNotEmpty()) {
                val more = iconButton(host, request.more, AppCompatResources.getDrawable(context, R.drawable.bridgekit_more_vert), tint, enabled = true) {}
                more.setOnClickListener { openMore(it, request, layout.more) }
                buttons.addView(more, LinearLayout.LayoutParams(px(BUTTON_DP), px(BUTTON_DP)))
            }
            val pill = MaterialCardView(context).apply {
                radius = px(SIZE_DP) / 2f
                cardElevation = px(ELEVATION_DP).toFloat()
                setCardBackgroundColor(MaterialColors.getColor(host, com.google.android.material.R.attr.colorSurfaceContainerHigh,
                    MaterialColors.getColor(host, com.google.android.material.R.attr.colorSurface)))
                addView(buttons, FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, px(SIZE_DP)))
            }
            row.addView(pill, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, px(SIZE_DP)))
        }

        row.addView(Space(context), LinearLayout.LayoutParams(0, 0, 1f))

        layout.primary?.let { index ->
            val item = request.items[index]
            val fab: View = if (item.label) {
                ExtendedFloatingActionButton(context).apply {
                    text = item.title
                    icon = Bridgekit.icon(context, item.androidIcon)
                }
            } else {
                FloatingActionButton(context).apply {
                    setImageDrawable(Bridgekit.icon(context, item.androidIcon))
                    contentDescription = item.title
                    TooltipCompat.setTooltipText(this, item.title)
                }
            }
            Bridgekit.tint(context, item.color)?.let { fab.backgroundTintList = ColorStateList.valueOf(it) }
            fab.apply {
                isEnabled = item.enabled
                alpha = if (item.enabled) 1f else DISABLED_ALPHA
                setOnClickListener { reply(index) }
            }
            row.addView(fab, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }

        val margin = px(MARGIN_DP)
        // Right above the web view, under Hotwire's progress, screenshot and
        // error views, as the FAB does.
        host.addView(row, Screen.aboveWebView(host), FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT).apply {
            gravity = Gravity.BOTTOM
            marginStart = margin
            marginEnd = margin
            bottomMargin = margin
        })
        ViewCompat.setOnApplyWindowInsetsListener(row) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.navigationBars())
            (view.layoutParams as? FrameLayout.LayoutParams)?.let { params ->
                params.bottomMargin = margin + FabInsets.overlap(bars.bottom, host)
                params.marginStart = margin + bars.left
                params.marginEnd = margin + bars.right
                view.layoutParams = params
            }
            view.isVisible = !insets.isVisible(WindowInsetsCompat.Type.ime())
            insets
        }
        ViewCompat.requestApplyInsets(row)

        // The page ends above the bar rather than under it.
        host.findViewById<View>(dev.hotwire.navigation.R.id.hotwire_webView_container)?.let { container ->
            padded = container
            originalPadding = container.paddingBottom
            row.addOnLayoutChangeListener { view, _, top, _, _, _, _, _, _ ->
                val covered = if (view.isVisible) max(0, host.height - top) else 0
                if (container.paddingBottom != originalPadding + covered) container.updatePadding(bottom = originalPadding + covered)
            }
        }

        bar = row
        shown = request
        page.shown(url)
    }

    private fun iconButton(host: View, title: String, icon: android.graphics.drawable.Drawable?, tint: Int,
                           enabled: Boolean, onTap: () -> Unit): ImageButton =
        ImageButton(host.context).apply {
            val background = TypedValue()
            context.theme.resolveAttribute(android.R.attr.selectableItemBackgroundBorderless, background, true)
            setBackgroundResource(background.resourceId)
            setImageDrawable(icon?.mutate()?.also { DrawableCompat.setTint(it, tint) })
            contentDescription = title
            TooltipCompat.setTooltipText(this, title)
            isEnabled = enabled
            imageAlpha = if (enabled) 255 else (DISABLED_ALPHA * 255).roundToInt()
            setOnClickListener { onTap() }
        }

    /** Material's text button with an icon, for labels: the title shows. */
    private fun labelButton(host: View, title: String, icon: android.graphics.drawable.Drawable?, tint: Int,
                            enabled: Boolean, onTap: () -> Unit): MaterialButton =
        MaterialButton(host.context, null, androidx.appcompat.R.attr.borderlessButtonStyle).apply {
            text = title
            this.icon = icon
            iconTint = ColorStateList.valueOf(tint)
            setTextColor(tint)
            isAllCaps = false
            isEnabled = enabled
            alpha = if (enabled) 1f else DISABLED_ALPHA
            setOnClickListener { onTap() }
        }

    private fun openMore(anchor: View, request: ToolbarRequest, indexes: List<Int>) {
        popup?.dismiss()
        popup = PopupMenu(anchor.context, anchor, Gravity.END).apply {
            setForceShowIcon(true)
            indexes.forEachIndexed { order, index ->
                val item = request.items[index]
                menu.add(GROUP, index, order, menuTitle(anchor, item.title, item.destructive)).apply {
                    icon = Bridgekit.icon(anchor.context, item.androidIcon)
                    isEnabled = item.enabled
                }
            }
            setOnMenuItemClickListener { menuItem ->
                reply(menuItem.itemId)
                true
            }
            setOnDismissListener { if (popup === it) popup = null }
            show()
        }
    }

    private fun reply(index: Int) {
        replyTo("connect", Picker.selection(index))
    }

    private fun remove() {
        popup?.dismiss()
        popup = null
        bar?.let { (it.parent as? ViewGroup)?.removeView(it) }
        padded?.updatePadding(bottom = originalPadding)
        padded = null
        bar = null
        shown = null
        page.removed()
    }

    /** The screen stopped with the menu up: close it rather than leak it. */
    override fun onStop() {
        popup?.dismiss()
        popup = null
    }

    private companion object {
        const val GROUP = 2
        const val SIZE_DP = 56
        const val BUTTON_DP = 48
        const val PILL_PADDING_DP = 4
        const val MARGIN_DP = 16
        const val ELEVATION_DP = 3

        /** Material's disabled emphasis. */
        const val DISABLED_ALPHA = 0.38f
    }
}

/** A menu item's title, in the theme's colorError when it's destructive. */
internal fun menuTitle(view: View, title: String, destructive: Boolean): CharSequence {
    if (!destructive) return title
    val color = MaterialColors.getColor(view, androidx.appcompat.R.attr.colorError)
    return SpannableString(title).apply {
        setSpan(ForegroundColorSpan(color), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }
}

/**
 * Where each item goes, as indexes into the message's items: the pill's
 * buttons, the "more" menu and the primary button. The web sends at most
 * three bar items and one primary; any more are dropped here too.
 */
internal data class ToolbarLayout(val bar: List<Int>, val more: List<Int>, val primary: Int?) {
    companion object {
        const val LIMIT = 3

        fun of(items: List<ToolbarRequest.Item>): ToolbarLayout {
            val bar = items.indices.filter { items[it].placement !in setOf("primary", "more") }.take(LIMIT)
            val more = items.indices.filter { items[it].placement == "more" }
            val primary = items.indices.firstOrNull { items[it].placement == "primary" }
            return ToolbarLayout(bar, more, primary)
        }
    }
}
