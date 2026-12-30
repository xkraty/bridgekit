package dev.bridgekit

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.MotionEvent
import android.view.PixelCopy
import android.view.VelocityTracker
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.Window
import android.view.animation.DecelerateInterpolator
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.fragment.app.DialogFragment
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.core.config.Hotwire
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import java.util.WeakHashMap
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The native half of "pager": swiping sideways between pages of the same
 * kind (days, weeks, clients). The web half is bridgekit--pager (rendered by
 * Bridgekit::Pager); contract in docs/components/pager.md.
 *
 * Web → native:
 *   "connect"    { previous?, next?, position?, rtl, haptic?, again }  the URLs on either side
 *   "touch"      { turns, top, visible, at? }  a finger went down on the page
 *   "jump"       { visible }  the page is loading another by itself: a link
 *   "failed"     {}  the page asked for couldn't be loaded
 *   "disconnect" {}
 * Native → web, as the reply to "connect", when a swipe is let go:
 *   { direction: "previous" | "next" }  the web loads that page into its frame
 *
 * Two spare web views hold the neighbours, off either side of the screen. A
 * sideways drag puts a picture of the page over it and moves the three
 * together, like a ViewPager. Letting go past the middle, or with a fling,
 * asks the web for that page and slides the rest of the way; the neighbour
 * stays on screen until the web has painted the same page under it. With no
 * page on that side the content resists and springs back.
 *
 * A jump, to a page that wasn't beside this one, slides the picture away
 * over the new page once that is there.
 *
 * Only the pager's content moves: what the page has above it stays, and so
 * does the screen. Up and down stays the page's scroll, and a swipe from the
 * screen's edge stays the system's back gesture. It doesn't outlive the page
 * that sent it (see [ShownPage]).
 */
class PagerComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private enum class Phase { IDLE, DRAGGING, TURNING, RETURNING, JUMPING, LEAVING }

    private var phase = Phase.IDLE
    private var request: PagerRequest? = null
    private var stage: PagerStage? = null
    private var drag: PagerDrag? = null
    private val page = ShownPage("bridgekit--$name")

    /** While turning: what was on either side (the new page says something else), and what has happened. */
    private var turnedFrom: PagerRequest? = null
    private var painted = false
    private var settled = false
    private val giveUp = Runnable(::finish)

    /** Pull to refresh, off while the pager moves; it takes no request to keep out. */
    private var pausedRefresh: View? = null

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    private val webView: WebView get() = bridgeDelegate.destination.navigator.session.webView

    /** The window the page is in: its own for a page shown as a sheet. */
    private val window: Window?
        get() = bridgeDelegate.destination.fragment.let { (it as? DialogFragment)?.dialog?.window ?: it.activity?.window }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> PagerRequest.decode(message.jsonData)?.let { connect(it, message.metadata?.url) }
            "touch" -> PagerTouch.decode(message.jsonData)?.let { drag?.answer(it) }
            "jump" -> PagerTouch.decode(message.jsonData)?.let { jump(it.visible) }
            "failed" -> if (phase == Phase.TURNING) goBack() else if (phase == Phase.JUMPING) finish()
            // The page being turned goes before the new one connects.
            "disconnect" -> if (phase != Phase.TURNING && phase != Phase.JUMPING) remove()
            else -> Log.w(TAG, "Unknown $name event: ${message.event}")
        }
    }

    override fun onStart() {
        if (request != null && install()) loadNeighbours()
    }

    // The spare web views are only kept for the screen that is showing.
    override fun onStop() {
        uninstall()
    }

    private fun connect(request: PagerRequest, url: String?) {
        val isRepeat = request.again && this.request?.hasSameSides(request) == true
        val isForward = (request.position ?: 0.0) >= (this.request?.position ?: request.position ?: 0.0)
        this.request = request
        page.shown(url)
        val isNew = stage == null
        if (!install()) return

        when (phase) {
            Phase.IDLE -> if (isNew || !isRepeat) loadNeighbours()
            Phase.TURNING -> if (turnedFrom?.hasSameSides(request) != true) {
                painted = true
                finishTurn()
            }
            Phase.JUMPING -> if (!request.again) leave(isForward)
            Phase.DRAGGING, Phase.RETURNING, Phase.LEAVING -> Unit
        }
    }

    private fun remove() {
        request = null
        uninstall()
        page.removed()
    }

    private fun install(): Boolean {
        val host = bridgeDelegate.destination.hotwireView() ?: return false
        if (stage?.parent === host) return true
        uninstall()

        stage = PagerStage(host.context) { callback -> webView.evaluateJavascript(Pager.ATTRIBUTES, callback) }.also {
            host.addView(it, Screen.aboveWebView(host), FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT
            ))
        }
        drag = PagerDrag(webView, ::mayBegin, ::begin, ::moveTo, ::letGo) { if (phase == Phase.DRAGGING) goBack() }
            .also(PagerDrag::attach)
        return true
    }

    private fun uninstall() {
        reset()
        drag?.detach()
        drag = null
        stage?.let {
            it.clear()
            (it.parent as? ViewGroup)?.removeView(it)
        }
        stage = null
    }

    private fun loadNeighbours() {
        request?.let { stage?.load(it) }
    }

    private fun mayBegin() = phase == Phase.IDLE && request != null && stage != null

    private fun jump(visible: Float) {
        val stage = stage ?: return
        if (phase != Phase.IDLE) return
        phase = Phase.JUMPING
        stage.show(webView, visible, window, alone = true)
        stage.postDelayed(giveUp, Pager.TIMEOUT_MS)
    }

    private fun leave(isForward: Boolean) {
        val stage = stage ?: return
        phase = Phase.LEAVING
        val isToLeft = isForward != (request?.rtl ?: false)
        val width = stage.width.toFloat()
        stage.slideTo(if (isToLeft) -width else width, 0f) { if (phase == Phase.LEAVING) finish() }
    }

    private fun begin(touch: PagerTouch) {
        phase = Phase.DRAGGING
        pausedRefresh = (webView.parent as? View)?.takeIf { it.isEnabled }?.apply { isEnabled = false }
        stage?.run {
            show(webView, touch.visible, window)
            align(webView, touch)
        }
    }

    private fun moveTo(offset: Float) {
        val request = request ?: return
        val stage = stage ?: return
        if (phase != Phase.DRAGGING) return
        val hasPage = request.url(request.direction(offset)) != null
        stage.offset = if (hasPage) offset else Pager.resisted(offset, stage.width.toFloat())
    }

    private fun letGo(offset: Float, velocity: Float) {
        val request = request ?: return
        val stage = stage ?: return
        if (phase != Phase.DRAGGING) return
        val direction = request.direction(offset)
        val width = stage.width.toFloat()
        val fling = Pager.FLING_DP * stage.resources.displayMetrics.density
        if (request.url(direction) == null || !Pager.turns(offset, velocity, width, fling)) return goBack()

        phase = Phase.TURNING
        turnedFrom = request
        painted = false
        settled = false
        request.haptic?.let { Haptics.constant(it, Build.VERSION.SDK_INT) }?.let(webView::performHapticFeedback)
        // Asked for now rather than once it has slid in: it is usually there
        // by then.
        replyTo("connect", Messages.json.encodeToString(PagerTurn.serializer(), PagerTurn(direction)))
        stage.slideTo(if (offset < 0) -width else width, velocity) {
            if (phase == Phase.TURNING) {
                settled = true
                finishTurn()
            }
        }
        stage.postDelayed(giveUp, Pager.TIMEOUT_MS)
    }

    private fun goBack() {
        val stage = stage ?: return
        stage.removeCallbacks(giveUp)
        phase = Phase.RETURNING
        stage.slideTo(0f, 0f) { if (phase == Phase.RETURNING) finish() }
    }

    private fun finishTurn() {
        if (phase == Phase.TURNING && painted && settled) finish()
    }

    /** The page itself again, with its own neighbours. */
    private fun finish() {
        reset()
        loadNeighbours()
    }

    private fun reset() {
        phase = Phase.IDLE
        turnedFrom = null
        pausedRefresh?.isEnabled = true
        pausedRefresh = null
        stage?.removeCallbacks(giveUp)
        stage?.hidePicture()
    }
}

/** pager's "connect". */
@Serializable
internal data class PagerRequest(
    val previous: String? = null,
    val next: String? = null,
    val position: Double? = null,
    val rtl: Boolean = false,
    val haptic: String? = null,
    val again: Boolean = false
) {
    /** The page a drag of [offset] brings in: to the left the next one, or the previous where the page reads right to left. */
    fun direction(offset: Float) = if ((offset < 0) != rtl) Pager.NEXT else Pager.PREVIOUS

    fun url(direction: String) = if (direction == Pager.NEXT) next else previous

    fun hasSameSides(other: PagerRequest) = previous == other.previous && next == other.next

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "pager")
    }
}

/**
 * pager's "touch" (and "jump", with [visible] alone), in CSS px: where the
 * pager starts from the [top] of the document, where it starts showing on
 * screen, and the row there.
 */
@Serializable
internal data class PagerTouch(
    val turns: Boolean = false,
    val top: Float = 0f,
    val visible: Float = 0f,
    val at: Row? = null
) {
    /** A row of the page's (an hour), where the page shows from on screen, and how much of the row is above that. */
    @Serializable
    data class Row(val value: Double, val y: Double, val past: Double = 0.0)

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "pager")
    }
}

@Serializable
internal data class PagerTurn(val direction: String)

/** The rules, apart from the views so they can be tested alone. */
internal object Pager {
    const val PREVIOUS = "previous"
    const val NEXT = "next"

    /** How long a neighbour waits on screen for the page under it. */
    const val TIMEOUT_MS = 8_000L

    /** A fling, in dp per second, turns the page however short it was. */
    const val FLING_DP = 400f

    /** Whether letting go there turns the page: with a fling the same way, or past the middle without one back. */
    fun turns(offset: Float, velocity: Float, width: Float, fling: Float): Boolean {
        if (abs(velocity) > fling) return offset != 0f && (velocity < 0) == (offset < 0)
        return abs(offset) > width / 2
    }

    /** The rubber band past an end. */
    fun resisted(offset: Float, width: Float): Float {
        if (width <= 0f) return 0f
        val pulled = (1 - 1 / (abs(offset) * 0.55f / width + 1)) * width
        return if (offset < 0) -pulled else pulled
    }

    data class Placement(val scroll: Float, val down: Float)

    /**
     * Where a neighbour goes so that its pager starts level with the page's:
     * how far it is scrolled, and how far down its web view moves when it
     * has less above the pager than is scrolled away.
     */
    fun placement(scroll: Float, top: Float, neighbourTop: Float?): Placement {
        val wanted = scroll + (neighbourTop ?: top) - top
        return Placement(max(0f, wanted), max(0f, -wanted))
    }

    /** The page's data- attributes on <html>, which say what the app draws: a neighbour hides the same elements. */
    const val ATTRIBUTES = "({ ...document.documentElement.dataset })"

    /** Gives a neighbour the page's [attributes] (a JSON object) and returns where its pager starts. */
    fun prepareScript(attributes: String) = """
        (() => {
          Object.assign(document.documentElement.dataset, $attributes)
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          return page ? page.getBoundingClientRect().top + window.scrollY : null
        })()
    """.trimIndent()

    /** Where a neighbour has the row this page is at, as how far to scroll it, or null (bridgekit--pager-web). */
    fun alignScript(row: PagerTouch.Row) = """
        (() => {
          const detail = { value: ${row.value}, y: ${row.y}, past: ${row.past} }
          document.dispatchEvent(new CustomEvent("bridgekit--pager:align", { detail }))
          return detail.scroll ?? null
        })()
    """.trimIndent()
}

/**
 * A one-finger sideways drag on the web view, once the page has said that a
 * drag from there may turn it. The web view gets every touch until then, and
 * a cancel when the pager takes over.
 */
internal class PagerDrag(
    private val webView: WebView,
    private val mayBegin: () -> Boolean,
    private val onBegin: (touch: PagerTouch) -> Unit,
    private val onMove: (offset: Float) -> Unit,
    private val onLetGo: (offset: Float, velocity: Float) -> Unit,
    private val onCancel: () -> Unit
) : View.OnTouchListener {
    private val slop = ViewConfiguration.get(webView.context).scaledTouchSlop
    private var touch: PagerTouch? = null
    private var declined = true
    private var dragging = false
    private var downX = 0f
    private var downY = 0f
    private var startX = 0f
    private var velocity: VelocityTracker? = null

    fun attach() {
        owners[webView] = this
        webView.setOnTouchListener(this)
    }

    /** The web view is shared: the next screen's pager may have it already. */
    fun detach() {
        endTracking()
        if (owners[webView] !== this) return
        owners.remove(webView)
        webView.setOnTouchListener(null)
    }

    /** The page's answer to the finger that went down. */
    fun answer(touch: PagerTouch) {
        this.touch = touch
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouch(view: View, event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                endTracking()
                touch = null
                declined = false
                downX = event.rawX
                downY = event.rawY
                velocity = VelocityTracker.obtain()
            }
            MotionEvent.ACTION_POINTER_DOWN -> if (!dragging) declined = true
        }
        velocity?.addMovement(event)
        return if (dragging) drag(event) else watch(event)
    }

    /** Before the drag: sideways past the slop starts it; up or down first leaves the finger to the page. */
    private fun watch(event: MotionEvent): Boolean {
        if (event.actionMasked != MotionEvent.ACTION_MOVE || declined) return false
        val x = event.rawX - downX
        val y = event.rawY - downY
        if (abs(y) > slop && abs(y) >= abs(x) || touch?.turns == false) declined = true
        val touch = touch
        if (declined || touch == null || abs(x) <= slop || abs(x) <= abs(y) || !mayBegin()) return false

        dragging = true
        startX = event.rawX
        webView.parent?.requestDisallowInterceptTouchEvent(true)
        MotionEvent.obtain(event).let {
            it.action = MotionEvent.ACTION_CANCEL
            webView.onTouchEvent(it)
            it.recycle()
        }
        onBegin(touch)
        return true
    }

    private fun drag(event: MotionEvent): Boolean {
        val offset = event.rawX - startX
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> onMove(offset)
            MotionEvent.ACTION_UP -> {
                val speed = velocity?.run {
                    computeCurrentVelocity(1000)
                    xVelocity
                } ?: 0f
                endTracking()
                onLetGo(offset, speed)
            }
            MotionEvent.ACTION_CANCEL -> {
                endTracking()
                onCancel()
            }
        }
        return true
    }

    private fun endTracking() {
        dragging = false
        declined = true
        velocity?.recycle()
        velocity = null
    }

    private companion object {
        val owners = WeakHashMap<WebView, PagerDrag>()
    }
}

/**
 * The part of the screen that moves: the page's picture, with a neighbour on
 * either side. Clear and untouchable, so the page shows and works through it
 * until a drag.
 */
@SuppressLint("ViewConstructor")
internal class PagerStage(
    context: Context,
    private val attributes: ((String?) -> Unit) -> Unit
) : FrameLayout(context) {
    private var previous: PagerNeighbour? = null
    private var next: PagerNeighbour? = null
    private var picture: ImageView? = null
    private var rtl = false
    private var animator: ValueAnimator? = null

    var offset = 0f
        set(value) {
            field = value
            place()
        }

    init {
        // The page's own links to either side are what TalkBack uses.
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        // A neighbour with an autofocus field mustn't open the keyboard.
        descendantFocusability = FOCUS_BLOCK_DESCENDANTS
        // The sides are the page's (rtl), not the layout's.
        layoutDirection = LAYOUT_DIRECTION_LTR
    }

    // Every touch goes to the page underneath.
    override fun dispatchTouchEvent(event: MotionEvent) = false

    override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int) {
        super.onSizeChanged(width, height, oldWidth, oldHeight)
        place()
    }

    fun load(request: PagerRequest) {
        rtl = request.rtl
        previous = neighbour(previous, request.previous)
        next = neighbour(next, request.next)
        place()
    }

    fun clear() {
        hidePicture()
        listOfNotNull(previous, next).forEach(::discard)
        previous = null
        next = null
    }

    /** Puts a picture of the page over it, from [visible] (CSS px on screen) down; [alone], without the neighbours. */
    fun show(webView: WebView, visible: Float, window: Window?, alone: Boolean = false) {
        hidePicture()
        if (width == 0 || height == 0) return
        clipBounds = Rect(0, (visible * resources.displayMetrics.density).roundToInt().coerceIn(0, height), width, height)
        val background = MaterialColors.getColor(this, android.R.attr.colorBackground, Color.WHITE)
        listOfNotNull(previous, next).forEach { it.webView.visibility = if (alone) INVISIBLE else VISIBLE }

        val picture = ImageView(context)
        this.picture = picture
        takePicture(webView, background, window) { bitmap ->
            // Let go of meanwhile.
            if (this.picture !== picture) return@takePicture
            picture.setImageBitmap(bitmap)
            addView(picture, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
            // Behind a page pulled past its end, or a neighbour still loading.
            if (!alone) setBackgroundColor(background)
            place()
        }
        place()
    }

    /**
     * A copy of the screen, which arrives a frame later: a web view drawn
     * into a bitmap gets some of what scrolls inside the page wrong (a
     * sideways row comes out squashed). It is drawn only where something of
     * the app's covers the page (a floating button), which is on the copy
     * too, or when there is no copy.
     */
    private fun takePicture(webView: WebView, background: Int, window: Window?, onReady: (Bitmap) -> Unit) {
        val over = whatIsOver()
        val drawn = lazy { draw(webView, background) }
        if (window == null) return onReady(drawn.value)
        // Now, as the page looks now.
        if (over.isNotEmpty()) drawn.value

        val at = IntArray(2).also(::getLocationInWindow)
        val copy = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            PixelCopy.request(window, Rect(at[0], at[1], at[0] + width, at[1] + height), copy, { result ->
                if (result != PixelCopy.SUCCESS) return@request onReady(drawn.value)
                if (over.isNotEmpty()) Canvas(copy).run { over.forEach { drawBitmap(drawn.value, it, it, null) } }
                onReady(copy)
            }, Handler(Looper.getMainLooper()))
        } catch (error: IllegalArgumentException) {
            Log.w(TAG, "No copy of the screen for pager, drawing the page", error)
            onReady(drawn.value)
        }
    }

    private fun draw(webView: WebView, background: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        Canvas(bitmap).run {
            drawColor(background)
            translate(-webView.scrollX.toFloat(), -webView.scrollY.toFloat())
            webView.draw(this)
        }
        return bitmap
    }

    /** Where the screen's other views cover this one, with room for their shadows. */
    private fun whatIsOver(): List<Rect> {
        val host = parent as? ViewGroup ?: return emptyList()
        val shadow = (SHADOW_DP * resources.displayMetrics.density).roundToInt()
        return (0 until host.childCount).map(host::getChildAt)
            .filter { it !== this && it.isShown && (it.z > z || host.indexOfChild(it) > host.indexOfChild(this)) }
            .map { Rect(it.left - left - shadow, it.top - top - shadow, it.right - left + shadow, it.bottom - top + shadow) }
            .filter { it.intersect(0, 0, width, height) }
    }

    /** Scrolls the neighbours to where the page is. */
    fun align(webView: WebView, touch: PagerTouch) {
        val top = touch.top * resources.displayMetrics.density
        listOfNotNull(previous, next).forEach { neighbour ->
            neighbour.align(webView.scrollY.toFloat(), top)
            touch.at?.let(neighbour::align)
        }
    }

    fun hidePicture() {
        animator?.cancel()
        animator = null
        picture?.let(::removeView)
        picture = null
        background = null
        clipBounds = null
        listOfNotNull(previous, next).forEach { it.webView.visibility = VISIBLE }
        offset = 0f
    }

    /** Slides the rest of the way, sooner after a fling. */
    fun slideTo(target: Float, velocity: Float, onEnd: () -> Unit) {
        animator?.cancel()
        val distance = abs(target - offset)
        val atFingerSpeed = if (velocity == 0f) SLIDE_MS else (3 * 1000 * distance / abs(velocity)).toLong()
        var cancelled = false
        animator = ValueAnimator.ofFloat(offset, target).apply {
            duration = min(SLIDE_MS, max(SLIDE_MS / 2, atFingerSpeed))
            interpolator = DecelerateInterpolator(2f)
            addUpdateListener { offset = it.animatedValue as Float }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationCancel(animation: Animator) {
                    cancelled = true
                }

                override fun onAnimationEnd(animation: Animator) {
                    if (!cancelled) onEnd()
                }
            })
            start()
        }
    }

    private fun neighbour(current: PagerNeighbour?, url: String?): PagerNeighbour? {
        if (url == null) {
            current?.let(::discard)
            return null
        }
        val neighbour = current ?: PagerNeighbour(context, attributes).also {
            addView(it.webView, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        }
        neighbour.load(url)
        return neighbour
    }

    private fun discard(neighbour: PagerNeighbour) {
        removeView(neighbour.webView)
        neighbour.webView.destroy()
    }

    /** Nothing moves until the picture is there: the page would show under the neighbour. */
    private fun place() {
        val offset = if (picture?.parent == null) 0f else offset
        val side = if (rtl) width else -width
        picture?.translationX = offset
        previous?.webView?.translationX = offset + side
        next?.webView?.translationX = offset - side
    }

    private companion object {
        const val SLIDE_MS = 300L
        const val SHADOW_DP = 20
    }
}

/** The page on one side, loaded ahead in a web view of its own. */
internal class PagerNeighbour(context: Context, private val attributes: ((String?) -> Unit) -> Unit) {
    /**
     * The app's own web view, so the server sees the same app and the same
     * signed-in person. No bridge answers in it.
     */
    val webView: WebView = Hotwire.config.makeCustomWebView(context)
    private val density = context.resources.displayMetrics.density
    private var top: Float? = null

    init {
        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String?) {
                attributes { page ->
                    if (!view.isAttachedToWindow) return@attributes
                    view.evaluateJavascript(Pager.prepareScript(page?.takeIf { it != "null" } ?: "{}")) { result ->
                        top = result?.toFloatOrNull()?.times(density)
                    }
                }
            }
        }
    }

    fun load(url: String) {
        top = null
        // What Turbo sends when it loads a page ahead.
        webView.loadUrl(url, mapOf("X-Sec-Purpose" to "prefetch"))
    }

    /** Scrolls it level with the page, or moves it down when it can't. */
    fun align(scroll: Float, top: Float) {
        val place = Pager.placement(scroll, top, this.top)
        scrollTo(place.scroll)
        webView.translationY = place.down
    }

    /** Scrolls it to the row the page is at, if it has it. */
    fun align(row: PagerTouch.Row) {
        webView.evaluateJavascript(Pager.alignScript(row)) { result ->
            result?.toFloatOrNull()?.let {
                scrollTo(it * density)
                webView.translationY = 0f
            }
        }
    }

    private fun scrollTo(y: Float) {
        val furthest = max(0, (webView.contentHeight * density).roundToInt() - webView.height)
        webView.scrollTo(0, min(y.roundToInt(), furthest))
    }
}
