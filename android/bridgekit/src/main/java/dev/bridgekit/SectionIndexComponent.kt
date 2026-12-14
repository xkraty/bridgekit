package dev.bridgekit

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.FrameLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlin.math.roundToInt

/**
 * The native half of "section-index": the strip of letters down the side of
 * a long list. The web half is bridgekit--section-index (rendered by
 * Bridgekit::SectionIndex); contract in docs/components/section-index.md.
 *
 * Web → native:
 *   "connect"    { label, haptic?, entries: [{ title, label?, live }] }
 *   "disconnect" remove the strip
 * Native → web, as the reply to "connect", once per jump:
 *   { index }    the entry to jump to; the web scrolls its section to the top
 *
 * A narrow strip at the end edge of the screen's HotwireView (which ends
 * above the bottom navigation), centred vertically: live letters in the
 * theme's primary colour, empty ones dimmed. A touch jumps to the letter
 * under it and a drag scrubs, each new letter playing the haptic (a clock
 * tick for selection). Scrubbing over an empty letter lands on the nearest
 * live one. TalkBack reads it as one control that scrolls forward and
 * backward through the live letters. It doesn't outlive the page that sent
 * it (see [ShownPage]).
 */
class SectionIndexComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var strip: SectionIndexStrip? = null
    private val page = ShownPage("bridgekit--$name")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> SectionIndexRequest.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown $name event: ${message.event}")
        }
    }

    private fun show(request: SectionIndexRequest, url: String?) {
        if (request.entries.none { it.live }) return remove()
        val host = bridgeDelegate.destination.hotwireView() ?: return

        // An update keeps the strip, so a finger on it isn't interrupted.
        strip?.takeIf { it.parent === host }?.let {
            it.request = request
            page.shown(url)
            return
        }
        remove()

        val strip = SectionIndexStrip(host.context, request) { index -> replyTo("connect", Picker.selection(index)) }
        val margin = (MARGIN_DP * host.resources.displayMetrics.density).roundToInt()
        host.addView(strip, Screen.aboveWebView(host), FrameLayout.LayoutParams(
            strip.widthPx, FrameLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
            topMargin = margin
            bottomMargin = margin
        })
        ViewCompat.setOnApplyWindowInsetsListener(strip) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            (view.layoutParams as? FrameLayout.LayoutParams)?.let { params ->
                params.marginEnd = bars.right
                params.bottomMargin = margin + FabInsets.overlap(bars.bottom, host)
                view.layoutParams = params
            }
            insets
        }
        ViewCompat.requestApplyInsets(strip)

        this.strip = strip
        page.shown(url)
    }

    private fun remove() {
        strip?.let { (it.parent as? android.view.ViewGroup)?.removeView(it) }
        strip = null
        page.removed()
    }

    private companion object {
        const val MARGIN_DP = 8
    }
}

/** section-index's "connect". */
@Serializable
internal data class SectionIndexRequest(
    val label: String? = null,
    val haptic: String? = null,
    val entries: List<Entry> = emptyList()
) {
    @Serializable
    data class Entry(val title: String, val label: String? = null, val live: Boolean = false) {
        /** What TalkBack reads: the label ("Other" for "#"), else the title. */
        val spoken: String get() = label ?: title
    }

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "section-index")
    }
}

/** The finger-to-entry math, apart from the view so it can be tested alone. */
internal object SectionIndexMath {
    /**
     * The entry under a finger at [y], for [count] rows spread evenly over
     * [height]; clamped, so dragging past either end keeps the first or the
     * last. null when there are no rows.
     */
    fun entryAt(y: Float, height: Float, count: Int): Int? {
        if (count <= 0) return null
        if (height <= 0f) return 0
        return ((y / height) * count).toInt().coerceIn(0, count - 1)
    }

    /** The live entry nearest [index]: itself, else the closest before it, else the closest after. */
    fun nearestLive(index: Int, live: List<Boolean>): Int? {
        if (live.isEmpty()) return null
        val start = index.coerceIn(0, live.size - 1)
        (start downTo 0).firstOrNull { live[it] }?.let { return it }
        return (start + 1 until live.size).firstOrNull { live[it] }
    }

    /** The next or previous live entry from [current] (none yet: the first or the last). */
    fun step(current: Int?, offset: Int, live: List<Boolean>): Int? {
        val indices = live.indices.filter { live[it] }
        if (indices.isEmpty()) return null
        val position = current?.let(indices::indexOf)?.takeIf { it >= 0 }
            ?: return if (offset > 0) indices.first() else indices.last()
        return indices[(position + offset).coerceIn(0, indices.size - 1)]
    }
}

/** The strip: draws the letters and turns a finger on it into jumps. */
@SuppressLint("ViewConstructor")
internal class SectionIndexStrip(
    context: Context,
    request: SectionIndexRequest,
    private val onJump: (Int) -> Unit
) : View(context) {

    var request: SectionIndexRequest = request
        set(value) {
            if (value == field) return
            field = value
            if (current?.let { it >= value.entries.size } == true) current = null
            updateDescription()
            requestLayout()
            invalidate()
        }

    private val density = resources.displayMetrics.density
    val widthPx = (WIDTH_DP * density).roundToInt()
    private val rowHeight = ROW_DP * density
    private val padding = PADDING_DP * density
    private var current: Int? = null

    private val liveColor = MaterialColors.getColor(this, com.google.android.material.R.attr.colorPrimary, 0xFF6750A4.toInt())
    private val emptyColor = MaterialColors.getColor(this, com.google.android.material.R.attr.colorOnSurface, 0xFF1C1B1F.toInt())
        .let { (it and 0x00FFFFFF) or 0x61000000 }
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 11f, resources.displayMetrics)
    }
    private val scrubbingBackground = GradientDrawable().apply {
        cornerRadius = widthPx / 2f
        setColor(MaterialColors.getColor(this@SectionIndexStrip, com.google.android.material.R.attr.colorSurfaceVariant, 0x22000000))
    }

    init {
        isClickable = true
        isFocusable = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        updateDescription()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val wanted = (request.entries.size * rowHeight + 2 * padding).roundToInt()
        setMeasuredDimension(widthPx, resolveSize(wanted, heightMeasureSpec))
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val entries = request.entries
        if (entries.isEmpty()) return
        val row = (height - 2 * padding) / entries.size
        // Shrink the letters when the strip had to be shorter than it wanted.
        val scale = (row / rowHeight).coerceAtMost(1f)
        val size = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 11f, resources.displayMetrics) * scale
        paint.textSize = size
        val baseline = -(paint.ascent() + paint.descent()) / 2
        entries.forEachIndexed { index, entry ->
            paint.color = if (entry.live) liveColor else emptyColor
            canvas.drawText(entry.title, width / 2f, padding + row * index + row / 2 + baseline, paint)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                current = null
                background = scrubbingBackground
                scrub(event.y)
            }
            MotionEvent.ACTION_MOVE -> scrub(event.y)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                background = null
                parent?.requestDisallowInterceptTouchEvent(false)
            }
        }
        return true
    }

    private fun scrub(y: Float) {
        val entries = request.entries
        val under = SectionIndexMath.entryAt(y - padding, height - 2 * padding, entries.size) ?: return
        val index = SectionIndexMath.nearestLive(under, entries.map { it.live }) ?: return
        if (index != current) jump(index)
    }

    private fun jump(index: Int) {
        current = index
        updateDescription()
        request.haptic?.let { Haptics.constant(it, Build.VERSION.SDK_INT) }?.let(::performHapticFeedback)
        onJump(index)
    }

    private fun updateDescription() {
        contentDescription = request.label
        val value = current?.let { request.entries.getOrNull(it)?.spoken }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) stateDescription = value
    }

    // TalkBack: one control; scroll forward or backward through the live letters.
    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.className = "android.widget.SeekBar"
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD)
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD)
    }

    override fun performAccessibilityAction(action: Int, arguments: Bundle?): Boolean {
        val offset = when (action) {
            AccessibilityNodeInfo.ACTION_SCROLL_FORWARD -> 1
            AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD -> -1
            else -> return super.performAccessibilityAction(action, arguments)
        }
        val next = SectionIndexMath.step(current, offset, request.entries.map { it.live }) ?: return false
        if (next != current) jump(next)
        return true
    }

    private companion object {
        const val WIDTH_DP = 24
        const val ROW_DP = 16
        const val PADDING_DP = 4
    }
}
