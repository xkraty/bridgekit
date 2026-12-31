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
import android.graphics.drawable.Drawable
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
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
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
 *   "connect"    { previous?, next?, above?, below?, pull?, release?, position?, rtl, haptic?,
 *                background?, again }
 *                the URLs on either side, and what is past the top and the bottom
 *   "touch"      { turns, pulls, top, visible, at? }  a finger went down on the page
 *   "jump"       { visible }  the page is loading another by itself: a link
 *   "failed"     { leaving? }  the page asked for couldn't be loaded; or something else came, to be visited whole
 *   "refresh"    {}  the pages may have changed: those loaded ahead are loaded again
 *   "disconnect" {}
 * Native → web, as the reply to "connect", when a swipe or a pull is let go:
 *   { direction: "previous" | "next" | "above" | "below" }  the web loads that page into its frame
 *   { direction, url, html? }  the same, to a web half that says "urls": the page by its URL, as it was loaded ahead
 *   { url }  the same for any page: a visit that [PagerRouteDecisionHandler] brought here
 *
 * Spare web views hold the neighbours, off either side of the screen, and one
 * page more where the swipes are going. A
 * sideways drag puts a picture of the page over it and moves the three
 * together, like a ViewPager. Letting go past the middle, or with a fling,
 * asks the web for that page and slides the rest of the way; the neighbour
 * stays on screen until the web has painted the same page under it. With no
 * page on that side the content resists and springs back.
 *
 * Another swipe needn't wait for that: it goes on from the page that came in,
 * and the one after it is loaded meanwhile. The web is then asked for the
 * last page only.
 *
 * A jump, to a page that wasn't beside this one, slides the picture away
 * over the new page once that is there.
 *
 * Pulling past the end of the page moves it out of the way of a [PagerPullTab]
 * that says what is there. Let go far enough, it goes the same way: the
 * picture slides up or down off the page above or below, once it is there.
 *
 * In a swipe only the pager's content moves: what the page has above it stays, and so
 * does the screen. Up and down stays the page's scroll, and a swipe from the
 * screen's edge stays the system's back gesture. It doesn't outlive the page
 * that sent it (see [ShownPage]).
 */
class PagerComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private enum class Phase { IDLE, DRAGGING, PULLING, TURNING, RETURNING, JUMPING, LEAVING }

    private var phase = Phase.IDLE
    private var request: PagerRequest? = null
    private var stage: PagerStage? = null
    private var drag: PagerDrag? = null
    private val page = ShownPage("bridgekit--$name")

    /** From the first swipe let go until the web has painted the page. */
    private var turn: PagerTurning? = null
    /** Whether it has slid all the way in. */
    private var settled = false
    /** Where the content was as the finger took it: 0, but for a page still sliding in. */
    private var start = 0f
    /** The page's last answer about a finger. */
    private var touch = PagerTouch()
    private val giveUp = Runnable(::finish)

    /**
     * The web isn't asked at once for a page that is still loading ahead: it
     * would be the same request twice.
     */
    private var isWaiting = false
    private val stopWaiting = Runnable { askForPage(isLate = true) }
    /** The pages loaded ahead may have changed since, and are loaded again once this one is still. */
    private var isStale = false
    /** A page to show once this one is still. */
    private var asked: String? = null

    /**
     * The page asked for turned out to have no pager, and is about to be
     * visited whole: not to be brought back here.
     */
    private var isLeaving = false

    /** Pull to refresh, off while the pager moves; it takes no request to keep out. */
    private var pausedRefresh: View? = null

    /** The same, off for as long as there is a page above: pulling down can't do both. */
    private var heldRefresh: View? = null

    /** Which way a pull that was let go leads. */
    private var pulledTo: String? = null
    private var armed = false

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    private val webView: WebView get() = bridgeDelegate.destination.navigator.session.webView

    /** The window the page is in: its own for a page shown as a sheet. */
    private val window: Window?
        get() = bridgeDelegate.destination.fragment.let { (it as? DialogFragment)?.dialog?.window ?: it.activity?.window }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> PagerRequest.decode(message.jsonData)?.let {
                isLeaving = false
                connect(it, message.metadata?.url)
            }
            "touch" -> PagerTouch.decode(message.jsonData)?.let {
                touch = it
                drag?.answer(it)
            }
            "jump" -> PagerTouch.decode(message.jsonData)?.let { jump(it.visible) }
            "failed" -> {
                isLeaving = PagerFailure.decode(message.jsonData)?.leaving == true
                asked = null
                when (phase) {
                    // Back to the page it started from, if the web still has that.
                    Phase.TURNING -> if (turn?.goesOn == true) finish() else goBack()
                    Phase.JUMPING -> finish()
                    Phase.DRAGGING -> turn = turn?.copy(hasFailed = true)
                    else -> Unit
                }
            }
            "refresh" -> {
                isStale = true
                if (phase == Phase.IDLE) loadNeighbours()
            }
            // The page being turned goes before the new one connects.
            "disconnect" -> if (turn == null && phase != Phase.JUMPING) remove()
            else -> Log.w(TAG, "Unknown $name event: ${message.event}")
        }
    }

    override fun onStart() {
        if (request == null || !install()) return
        holdRefresh()
        loadNeighbours()
    }

    // The spare web views are only kept for the screen that is showing.
    override fun onStop() {
        uninstall()
    }

    private fun connect(request: PagerRequest, url: String?) {
        val isRepeat = request.again && this.request?.hasSameSides(request) == true
        // The bridge may have dropped the first message of a new page.
        val isSame = request.again && this.request?.isSamePage(request) == true
        val isForward = (request.position ?: 0.0) >= (this.request?.position ?: request.position ?: 0.0)
        this.request = request
        page.shown(url)
        PagerScreens.add(bridgeDelegate.destination, this)
        val isNew = stage == null
        if (!install()) return
        holdRefresh()

        turn?.let {
            if (it.isPage(request, url)) {
                turn = it.copy(isPainted = true)
            } else if (it.goesOn) {
                // A page passed on the way; what was asked of the one before
                // it may have gone with that.
                turn = it.copy(isPainted = false)
                askForPage()
            }
        }

        when (phase) {
            Phase.IDLE -> if (isNew || !isRepeat) loadNeighbours()
            Phase.TURNING -> finishTurn()
            Phase.JUMPING -> if (!isSame) leave(isForward)
            Phase.DRAGGING, Phase.PULLING, Phase.RETURNING, Phase.LEAVING -> Unit
        }
    }

    /** Shows a page asked for elsewhere, on this screen. Whether it does. */
    fun show(url: String): Boolean {
        if (isLeaving) {
            isLeaving = false
            return false
        }
        asked = url
        if (phase == Phase.IDLE) showAsked()
        return true
    }

    private fun showAsked() {
        val url = asked ?: return
        if (request == null) return
        asked = null
        replyTo("connect", Messages.json.encodeToString(PagerShow.serializer(), PagerShow(url)))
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
            it.onLoaded = { if (isWaiting) askForPage() }
            host.addView(it, Screen.aboveWebView(host), FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT
            ))
        }
        drag = PagerDrag(webView, gestures).also(PagerDrag::attach)
        return true
    }

    private fun uninstall() {
        reset()
        heldRefresh?.isEnabled = true
        heldRefresh = null
        drag?.detach()
        drag = null
        stage?.let {
            it.clear()
            (it.parent as? ViewGroup)?.removeView(it)
        }
        stage = null
    }

    /** [again]: also the ones that are already there. */
    private fun loadNeighbours(again: Boolean = true) {
        val request = request ?: return
        val stage = stage ?: return
        stage.load(request, again || isStale)
        isStale = false
    }

    private fun mayBegin() = phase == Phase.IDLE && request != null && stage != null

    /**
     * Whether a swipe can go on from the page that is coming in, or has: it
     * is loaded, and the web can be asked for the one after it.
     */
    private fun mayGoOn() = phase == Phase.TURNING && request?.urls == true && stage?.sides != null

    private val gestures = object : PagerDrag.Gestures {
        override fun mayBegin() = this@PagerComponent.mayBegin() || mayGoOn()
        override fun goesOn(y: Float) = mayGoOn() && y >= (stage?.clipBounds?.top ?: 0)
        override fun onBegin(touch: PagerTouch?) = begin(touch)
        override fun onMove(offset: Float) = moveTo(offset)
        override fun onLetGo(offset: Float, velocity: Float) = letGo(offset, velocity)
        override fun mayPull(direction: String) = this@PagerComponent.mayBegin() && request?.other(direction) != null
        override fun onPull(direction: String, offset: Float) = pull(direction, offset)
        override fun onPullLetGo(direction: String) = pullLetGo(direction)
        override fun onCancel() = when (phase) {
            Phase.DRAGGING -> stay(0f)
            Phase.PULLING -> springBack()
            else -> Unit
        }
    }

    private fun holdRefresh() {
        val refresh = webView.parent as? View ?: return
        if (request?.above != null) {
            if (refresh.isEnabled) heldRefresh = refresh
            refresh.isEnabled = false
        } else if (heldRefresh != null) {
            heldRefresh?.isEnabled = true
            heldRefresh = null
        }
    }

    private fun pull(direction: String, offset: Float) {
        val request = request ?: return
        val stage = stage ?: return
        val other = request.other(direction) ?: return
        if (phase == Phase.IDLE) {
            phase = Phase.PULLING
            armed = false
        }
        if (phase != Phase.PULLING) return
        // Back past where it started, it stays there.
        val along = if (direction == Pager.BELOW) min(0f, offset) else max(0f, offset)
        val pulled = Pager.resisted(along, stage.height.toFloat())
        val progress = min(1f, abs(pulled) / (Pager.PULL_DP * stage.resources.displayMetrics.density))
        stage.pull(webView, pulled, direction, other, if (progress >= 1f) request.release else request.pull, progress)
        if (progress >= 1f && !armed && request.haptic != null) playHaptic("medium")
        armed = progress >= 1f
    }

    private fun pullLetGo(direction: String) {
        val stage = stage ?: return
        if (phase != Phase.PULLING) return
        if (!armed) return springBack()

        phase = Phase.JUMPING
        pulledTo = direction
        request?.haptic?.let(::playHaptic)
        // The page as it was let go stays as a picture until the other is
        // there; under it the page is back in place.
        stage.show(webView, 0f, window, alone = true) { stage.endPull(webView) }
        replyTo("connect", Messages.json.encodeToString(PagerTurn.serializer(), PagerTurn(direction)))
        stage.postDelayed(giveUp, Pager.TIMEOUT_MS)
    }

    private fun springBack() {
        phase = Phase.RETURNING
        stage?.pullBack(webView) {
            if (phase != Phase.RETURNING) return@pullBack
            reset()
            if (isStale) loadNeighbours()
        }
    }

    private fun playHaptic(type: String) {
        Haptics.constant(type, Build.VERSION.SDK_INT)?.let(webView::performHapticFeedback)
    }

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
        pulledTo?.let { direction ->
            stage.upright = true
            val height = stage.height.toFloat()
            stage.slideTo(if (direction == Pager.BELOW) -height else height, 0f) { if (phase == Phase.LEAVING) finish() }
            return
        }
        val isToLeft = isForward != (request?.rtl ?: false)
        val width = stage.width.toFloat()
        stage.slideTo(if (isToLeft) -width else width, 0f) { if (phase == Phase.LEAVING) finish() }
    }

    /** [answer]: what the page said of this finger; none for one that goes on from a page still coming in. */
    private fun begin(answer: PagerTouch?) {
        if (mayGoOn()) {
            phase = Phase.DRAGGING
            stage?.removeCallbacks(giveUp)
            start = stage?.catchSlide() ?: 0f
            return
        }
        val touch = answer ?: touch
        phase = Phase.DRAGGING
        start = 0f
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
        val moved = start + offset - stage.rest
        val hasPage = stage.url(request.direction(moved)) != null
        stage.offset = stage.rest + if (hasPage) moved else Pager.resisted(moved, stage.width.toFloat())
    }

    private fun letGo(offset: Float, velocity: Float) {
        val request = request ?: return
        val stage = stage ?: return
        if (phase != Phase.DRAGGING) return
        if (turn?.hasFailed == true) return finish()
        val moved = start + offset - stage.rest
        val direction = request.direction(moved)
        val fling = Pager.FLING_DP * stage.resources.displayMetrics.density
        val url = stage.url(direction)
        if (url == null || !Pager.turns(moved, velocity, stage.width.toFloat(), fling)) return stay(velocity)

        request.haptic?.let(::playHaptic)
        turn = PagerTurning(request, direction, url, goesOn = turn != null)
        stage.turn(direction)
        // Asked for now rather than once it has slid in: it is usually there
        // by then.
        askForPage()
        slideIn(velocity)
    }

    /** Not far enough: the page that was there comes back. */
    private fun stay(velocity: Float) = if (turn == null) goBack() else slideIn(velocity)

    /** [isLate]: not waiting for it any longer. */
    private fun askForPage(isLate: Boolean = false) {
        isWaiting = false
        stage?.removeCallbacks(stopWaiting)
        val turn = turn ?: return
        if (request?.urls == true && !isLate && stage?.isLoading == true) {
            isWaiting = true
            stage?.postDelayed(stopWaiting, Pager.LATE_MS)
            return
        }
        // The web asks the server itself for one that may have changed.
        val html = if (isStale) null else stage?.html
        val answer = if (request?.urls == true) PagerTurn(turn.direction, turn.url, html) else PagerTurn(turn.direction)
        replyTo("connect", Messages.json.encodeToString(PagerTurn.serializer(), answer))
    }

    private fun slideIn(velocity: Float) {
        val stage = stage ?: return
        phase = Phase.TURNING
        settled = false
        stage.slideTo(stage.rest, velocity) {
            if (phase == Phase.TURNING) {
                settled = true
                finishTurn()
            }
        }
        stage.removeCallbacks(giveUp)
        stage.postDelayed(giveUp, Pager.TIMEOUT_MS)
    }

    private fun goBack() {
        val stage = stage ?: return
        stage.removeCallbacks(giveUp)
        phase = Phase.RETURNING
        stage.slideTo(0f, 0f) { if (phase == Phase.RETURNING) finish() }
    }

    private fun finishTurn() {
        if (phase == Phase.TURNING && turn?.isPainted == true && settled) finish()
    }

    /** The page itself again, with its own neighbours. */
    private fun finish() {
        reset()
        loadNeighbours(again = false)
        showAsked()
    }

    private fun reset() {
        phase = Phase.IDLE
        turn = null
        start = 0f
        pulledTo = null
        armed = false
        pausedRefresh?.isEnabled = true
        pausedRefresh = null
        isWaiting = false
        stage?.removeCallbacks(stopWaiting)
        stage?.removeCallbacks(giveUp)
        stage?.endPull(webView)
        stage?.hidePicture()
    }
}

/** pager's "connect". */
@Serializable
internal data class PagerRequest(
    val previous: String? = null,
    val next: String? = null,
    val above: PagerOther? = null,
    val below: PagerOther? = null,
    val pull: String? = null,
    val release: String? = null,
    val position: Double? = null,
    val rtl: Boolean = false,
    val haptic: String? = null,
    val background: String? = null,
    /** Whether the web takes a swipe's page by its URL. */
    val urls: Boolean = false,
    val again: Boolean = false
) {
    /** The page a drag of [offset] brings in: to the left the next one, or the previous where the page reads right to left. */
    fun direction(offset: Float) = if ((offset < 0) != rtl) Pager.NEXT else Pager.PREVIOUS

    val sides get() = PagerSides(previous, next)

    /** What a pull past the top or the bottom leads to. */
    fun other(direction: String) = if (direction == Pager.BELOW) below else above

    fun hasSameSides(other: PagerRequest) = sides == other.sides

    fun isSamePage(other: PagerRequest) = copy(again = other.again) == other

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "pager")
    }
}

/** What is past the top or the bottom of the page. */
@Serializable
internal data class PagerOther(val label: String, val detail: String? = null)

/**
 * pager's "touch" (and "jump", with [visible] alone), in CSS px: where the
 * pager starts from the [top] of the document, where it starts showing on
 * screen, and the row there.
 */
@Serializable
internal data class PagerTouch(
    val turns: Boolean = false,
    val pulls: Boolean = false,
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
internal data class PagerTurn(val direction: String, val url: String? = null, val html: String? = null)

/** The URLs on either side of a page. */
internal data class PagerSides(val previous: String? = null, val next: String? = null) {
    fun url(direction: String) = if (direction == Pager.NEXT) next else previous
}

/**
 * A swipe, or several, on the way to a page. [from] is what the web had: the
 * new page says something else. [goesOn] when it left from a page the web
 * hadn't got to yet.
 */
internal data class PagerTurning(
    val from: PagerRequest,
    val direction: String,
    val url: String,
    val goesOn: Boolean,
    val isPainted: Boolean = false,
    val hasFailed: Boolean = false
) {
    fun isPage(request: PagerRequest, at: String?) = if (goesOn) at == url else !from.hasSameSides(request)
}

/** What a page loaded ahead says of itself: where its pager starts, what is beside it, and its frame as the server sent it. */
@Serializable
internal data class PagerPage(val top: Float? = null, val previous: String? = null, val next: String? = null, val html: String? = null, val height: Float? = null) {
    val sides get() = PagerSides(previous, next)

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "pager")
    }
}

@Serializable
internal data class PagerFailure(val leaving: Boolean = false) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "pager")
    }
}

@Serializable
internal data class PagerShow(val url: String)

/** The rules, apart from the views so they can be tested alone. */
internal object Pager {
    const val PREVIOUS = "previous"
    const val NEXT = "next"
    const val ABOVE = "above"
    const val BELOW = "below"

    /** How far a pull moves the page, in dp, for letting go to count: about twice that for the finger. */
    const val PULL_DP = 80f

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

    /** How long the web waits for a page loading ahead before it asks itself. */
    const val LATE_MS = 1_500L

    /** How often a page loaded ahead is asked about itself, 50 ms apart. */
    const val ASKS = 40

    /** After how many it is shown anyway. */
    const val PATIENCE = 6

    /** The page's data- attributes on <html>, which say what the app draws: a neighbour hides the same elements. */
    const val ATTRIBUTES = """
        (() => {
          const root = document.documentElement
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          return ({
            dataset: { ...root.dataset }, height: root.clientHeight,
            top: page && page.getBoundingClientRect().top + window.scrollY
          })
        })()
    """

    /** Gives a neighbour the page's [attributes] (a JSON object) and returns what it says of itself ([PagerPage]). */
    fun prepareScript(attributes: String) = """
        (() => {
          const shown = $attributes
          const root = document.documentElement
          Object.assign(root.dataset, shown.dataset)
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          // As high as the page has room for its own: here there may be nothing
          // above the pager, and on iOS the web view goes on under the bars.
          const top = page ? page.getBoundingClientRect().top + window.scrollY : 0
          if (page && shown.height && getComputedStyle(root).height === window.innerHeight + "px") {
            root.style.height = shown.height - Math.max(0, (shown.top ?? top) - top) + "px"
          }
          const link = name => document.querySelector('[data-bridgekit--pager-target~="' + name + '"]')?.href
          const source = {}
          document.dispatchEvent(new CustomEvent("bridgekit--pager:source", { detail: source }))
          return page && {
            top: page.getBoundingClientRect().top + window.scrollY,
            height: Math.max(root.offsetHeight, document.body.scrollHeight),
            previous: link("previous"), next: link("next"), html: source.html
          }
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
 * A one-finger drag on the web view, sideways or past the end of the page,
 * once the page has said that one from there may turn it. The web view gets
 * every touch until then, and a cancel when the pager takes over.
 */
internal class PagerDrag(private val webView: WebView, private val gestures: Gestures) : View.OnTouchListener {
    interface Gestures {
        fun mayBegin(): Boolean

        /** Whether a finger there goes on from a page still coming in. The web may have another one, or none: it isn't asked. */
        fun goesOn(y: Float): Boolean
        fun onBegin(touch: PagerTouch?)
        fun onMove(offset: Float)
        fun onLetGo(offset: Float, velocity: Float)
        fun mayPull(direction: String): Boolean
        fun onPull(direction: String, offset: Float)
        fun onPullLetGo(direction: String)
        fun onCancel()
    }

    private enum class Mode { WATCHING, DRAGGING, PULLING, OVER }

    private val slop = ViewConfiguration.get(webView.context).scaledTouchSlop
    private var mode = Mode.OVER
    private var touch: PagerTouch? = null
    private var isGoingOn = false

    /** Whether the finger went up or down first, which leaves only a pull. */
    private var declined = false
    private var downX = 0f
    private var downY = 0f
    private var startX = 0f

    /** Where the finger was when the page last could scroll either way. */
    private var endX = 0f
    private var endY = 0f
    private var startY = 0f
    private var direction = Pager.BELOW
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
                mode = Mode.WATCHING
                touch = null
                isGoingOn = gestures.goesOn(event.y)
                declined = false
                downX = event.rawX
                downY = event.rawY
                endX = downX
                endY = downY
                velocity = VelocityTracker.obtain()
            }
            MotionEvent.ACTION_POINTER_DOWN -> if (mode == Mode.WATCHING) mode = Mode.OVER
        }
        velocity?.addMovement(event)
        return when (mode) {
            Mode.WATCHING -> watch(event)
            Mode.DRAGGING, Mode.PULLING -> drag(event)
            Mode.OVER -> false
        }
    }

    /** Before the drag: sideways past the slop starts it; up or down first leaves the finger to the page, until its end. */
    private fun watch(event: MotionEvent): Boolean {
        if (event.actionMasked != MotionEvent.ACTION_MOVE) return false
        val x = event.rawX - downX
        val y = event.rawY - downY
        if (abs(y) > slop && abs(y) >= abs(x) || touch?.turns == false && !isGoingOn) declined = true
        val touch = touch
        if (touch == null && !isGoingOn) return false

        if (!declined && abs(x) > slop && abs(x) > abs(y) && gestures.mayBegin()) {
            mode = Mode.DRAGGING
            startX = event.rawX
            takeOver(event)
            gestures.onBegin(touch)
            return true
        }
        return touch?.pulls == true && watchTheEnd(event)
    }

    private fun watchTheEnd(event: MotionEvent): Boolean {
        val isAtTop = !webView.canScrollVertically(-1)
        val isAtBottom = !webView.canScrollVertically(1)
        val x = event.rawX - endX
        val y = event.rawY - endY
        if (!isAtTop && !isAtBottom) {
            endX = event.rawX
            endY = event.rawY
            return false
        }
        if (abs(y) <= slop || abs(y) <= abs(x)) return false
        val direction = if (y < 0) Pager.BELOW else Pager.ABOVE
        if (!(if (y < 0) isAtBottom else isAtTop) || !gestures.mayPull(direction)) return false

        mode = Mode.PULLING
        this.direction = direction
        startY = event.rawY
        takeOver(event)
        gestures.onPull(direction, 0f)
        return true
    }

    private fun takeOver(event: MotionEvent) {
        webView.parent?.requestDisallowInterceptTouchEvent(true)
        MotionEvent.obtain(event).let {
            it.action = MotionEvent.ACTION_CANCEL
            webView.onTouchEvent(it)
            it.recycle()
        }
    }

    private fun drag(event: MotionEvent): Boolean {
        val isPull = mode == Mode.PULLING
        val offset = event.rawX - startX
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> if (isPull) gestures.onPull(direction, event.rawY - startY) else gestures.onMove(offset)
            MotionEvent.ACTION_UP -> {
                val speed = velocity?.run {
                    computeCurrentVelocity(1000)
                    xVelocity
                } ?: 0f
                endTracking()
                if (isPull) gestures.onPullLetGo(direction) else gestures.onLetGo(offset, speed)
            }
            MotionEvent.ACTION_CANCEL -> {
                endTracking()
                gestures.onCancel()
            }
        }
        return true
    }

    private fun endTracking() {
        mode = Mode.OVER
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
    private val row: PagerRow<PagerNeighbour> = PagerRow { makeNeighbour() }
    private var picture: ImageView? = null
    private var rtl = false
    private var at: Pair<Float, PagerTouch>? = null
    private var animator: ValueAnimator? = null
    private var tab: PagerPullTab? = null

    /** The page's own colour, behind what moves. */
    private var pageColor: Int? = null

    /** Whether the picture is over the page itself, without the neighbours. */
    private var isAlone = false

    /** What was behind the web view before a pull moved it. */
    private var behind: Drawable? = null

    var offset = 0f
        set(value) {
            field = value
            place()
        }

    /** What is on either side of the page in the middle, once that is known. */
    val sides get() = row.sides

    /** The page in the middle as the server sent it, unless it is the one the swipes started from. */
    val html get() = row.current?.page?.html

    /** Whether that page is still on its way. */
    val isLoading get() = row.current?.isLoading == true

    /** The page in the middle has loaded, or won't. */
    var onLoaded: () -> Unit = {}

    /** The offset with that page in the middle. */
    val rest get() = -x(row.index)

    /** Whether the picture leaves up or down, after a pull. */
    var upright = false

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

    fun url(direction: String) = sides?.url(direction)

    /** The page's own neighbours. Unless [again], one that is there already, from a swipe, only changes places. */
    fun load(request: PagerRequest, again: Boolean = true) {
        rtl = request.rtl
        pageColor = request.background?.let { runCatching { Color.parseColor(it) }.getOrNull() }
        at = null
        row.load(request.sides, again, further = request.urls).forEach(::discard)
        place()
    }

    /** A swipe was let go: the page on that side is the one to rest at, and the one after it is loaded. */
    fun turn(direction: String) {
        row.turn(direction)
        place()
    }

    fun clear() {
        hidePicture()
        row.clear().forEach(::discard)
    }

    /** Puts a picture of the page over it, from [visible] (CSS px on screen) down; [alone], without the neighbours. */
    fun show(webView: WebView, visible: Float, window: Window?, alone: Boolean = false, onShown: () -> Unit = {}) {
        hidePicture()
        if (width == 0 || height == 0) return
        clipBounds = Rect(0, (visible * resources.displayMetrics.density).roundToInt().coerceIn(0, height), width, height)
        val background = pageColor()
        isAlone = alone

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
            onShown()
        }
        place()
    }

    private fun pageColor() = pageColor ?: MaterialColors.getColor(this, android.R.attr.colorBackground, Color.WHITE)

    /** Moves the page [pulled] px out of the way of what is past its end. */
    fun pull(webView: WebView, pulled: Float, direction: String, other: PagerOther, hint: String?, progress: Float) {
        val tab = tab ?: PagerPullTab(context, isBelow = direction == Pager.BELOW).also {
            tab = it
            addView(it, it.placement())
            (webView.parent as? View)?.run {
                behind = background
                setBackgroundColor(pageColor())
            }
        }
        tab.show(other, hint, progress)
        tab.translationY = if (direction == Pager.BELOW) height + pulled + tab.gap else pulled - tab.gap - tab.tall
        webView.translationY = pulled
    }

    /** Lets the page back to its end. */
    fun pullBack(webView: WebView, onEnd: () -> Unit) {
        val from = webView.translationY
        val tabFrom = tab?.translationY ?: 0f
        animate(from, 0f, SLIDE_MS / 2, {
            webView.translationY = it
            tab?.translationY = tabFrom + it - from
        }, onEnd)
    }

    fun endPull(webView: WebView) {
        val tab = tab ?: return
        removeView(tab)
        this.tab = null
        webView.translationY = 0f
        (webView.parent as? View)?.background = behind
        behind = null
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
            translate(-webView.scrollX.toFloat(), webView.translationY - webView.scrollY)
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

    /** Scrolls the neighbours to where the page is, and those still loading once they are there. */
    fun align(webView: WebView, touch: PagerTouch) {
        at = webView.scrollY.toFloat() to touch
        row.pages.values.forEach(::align)
    }

    private fun align(neighbour: PagerNeighbour) {
        val (scroll, touch) = at ?: return
        neighbour.align(scroll, touch.top * resources.displayMetrics.density)
        touch.at?.let(neighbour::align)
    }

    /** Stops where it is, for a finger to take over. Returns the offset there. */
    fun catchSlide(): Float {
        animator?.cancel()
        animator = null
        return offset
    }

    fun hidePicture() {
        animator?.cancel()
        animator = null
        picture?.let(::removeView)
        picture = null
        background = null
        clipBounds = null
        isAlone = false
        offset = 0f
        upright = false
    }

    /** Slides the rest of the way, sooner after a fling. */
    fun slideTo(target: Float, velocity: Float, onEnd: () -> Unit) {
        val distance = abs(target - offset)
        val atFingerSpeed = if (velocity == 0f) SLIDE_MS else (3 * 1000 * distance / abs(velocity)).toLong()
        animate(offset, target, min(SLIDE_MS, max(SLIDE_MS / 2, atFingerSpeed)), { offset = it }, onEnd)
    }

    private fun animate(from: Float, to: Float, duration: Long, onUpdate: (Float) -> Unit, onEnd: () -> Unit) {
        animator?.cancel()
        var cancelled = false
        animator = ValueAnimator.ofFloat(from, to).apply {
            this.duration = duration
            interpolator = DecelerateInterpolator(2f)
            addUpdateListener { onUpdate(it.animatedValue as Float) }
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

    private fun makeNeighbour(): PagerNeighbour = PagerNeighbour(context, attributes).also {
        it.onReady = {
            align(it)
            if (row.isReady(it)) place()
        }
        it.onLoaded = { if (it === row.current) onLoaded() }
        // Under the picture, whichever comes first.
        addView(it.webView, 0, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    private fun discard(neighbour: PagerNeighbour) {
        removeView(neighbour.webView)
        neighbour.webView.destroy()
    }

    /** Nothing moves until the picture is there: the page would show under the neighbour. */
    private fun place() {
        val offset = if (picture?.parent == null) 0f else offset
        picture?.translationX = if (upright) 0f else offset
        picture?.translationY = if (upright) offset else 0f
        if (upright) return
        row.pages.forEach { (place, neighbour) ->
            neighbour.webView.translationX = offset + x(place)
            neighbour.webView.visibility = if (isAlone) INVISIBLE else VISIBLE
        }
        row.spares.forEach { it.webView.visibility = INVISIBLE }
    }

    /** Where a page is in the row, sideways. */
    private fun x(place: Int) = (if (rtl) -place else place) * width.toFloat()

    private companion object {
        const val SLIDE_MS = 300L
        const val SHADOW_DP = 20
    }
}

/** A page loaded ahead. */
internal interface PagerAhead {
    val url: String?

    /** null until it has loaded. */
    val page: PagerPage?

    /** Until it has said all of itself, or failed. */
    val isLoading: Boolean

    fun load(url: String)
}

/**
 * The pages in a row by their place in it, 0 being the one the web shows (its
 * picture, during a swipe). Swipes in a row go further along it.
 */
internal class PagerRow<P : PagerAhead>(private val make: () -> P) {
    private val places = sortedMapOf<Int, P>()
    private var own = PagerSides()
    val pages: Map<Int, P> get() = places

    /** Out of reach, for the next page to load. */
    var spares = emptyList<P>()
        private set

    /** The one in the middle of the screen, or on its way there. */
    var index = 0
        private set

    /** Which way the swipes go: one more page is kept loaded there, so the next quick swipe finds it. */
    private var heading = Pager.NEXT
    private var hasFurther = false
    private val step get() = if (heading == Pager.NEXT) 1 else -1

    /** null for the page the swipes started from. */
    val current: P? get() = places[index]

    /** What is on either side of it, once that is known. */
    val sides: PagerSides? get() = if (index == 0) own else current?.page?.sides

    /**
     * The neighbours of the page the web shows, and with [further] the one
     * after that where the swipes are going; returns the ones there is no more
     * use for.
     */
    fun load(sides: PagerSides, again: Boolean, further: Boolean = false): List<P> {
        spares = spares + places.values
        places.clear()
        own = sides
        index = 0
        hasFurther = further
        if (!again) reclaim()
        loadAround()
        // One is enough for the next swipes.
        val free = spares.dropLast(1)
        spares = spares.takeLast(1)
        return free
    }

    fun turn(direction: String) {
        heading = direction
        index += step
        val far = places.keys.filter { abs(it - index) > 2 }
        spares = spares + far.mapNotNull(places::remove)
        loadAround()
    }

    /** A page has loaded. Whether another now is, as this one knows its URL. */
    fun isReady(page: P): Boolean = places.containsValue(page) && loadAround()

    /** The pages to have loaded, once their URLs are known. */
    private fun wanted(): List<Pair<Int, String>> {
        val furtherUrl = if (hasFurther) places[index + step]?.page?.sides?.url(heading) else null
        return listOf(index - 1 to sides?.previous, index + 1 to sides?.next, index + 2 * step to furtherUrl)
            .mapNotNull { (place, url) -> url?.let { place to it } }
    }

    /**
     * Puts those that are loaded in their new places. Twice, as the further
     * ones are known by the nearer. Behind, a second one is only kept, for
     * turning around, and not loaded.
     */
    private fun reclaim() = repeat(2) {
        val behind = places[index - step]?.page?.sides?.url(if (heading == Pager.NEXT) Pager.PREVIOUS else Pager.NEXT)
        for ((place, url) in wanted() + listOfNotNull(behind?.let { index - 2 * step to it })) {
            if (place in places) continue
            val found = spares.firstOrNull { it.url == url && (it.page != null || it.isLoading) } ?: continue
            spares = spares - found
            places[place] = found
        }
    }

    private fun loadAround(): Boolean {
        // The picture is at 0.
        val missing = wanted().filter { (place, _) -> place != 0 && place !in places }
        for ((place, url) in missing) {
            val spare = spares.lastOrNull()
            if (spare != null) spares = spares.dropLast(1)
            places[place] = (spare ?: make()).also { it.load(url) }
        }
        return missing.isNotEmpty()
    }

    /** Returns them all. */
    fun clear(): List<P> {
        val all = places.values + spares
        places.clear()
        spares = emptyList()
        index = 0
        return all
    }
}

/** The page on one side, loaded ahead in a web view of its own. */
internal class PagerNeighbour(context: Context, private val attributes: ((String?) -> Unit) -> Unit) : PagerAhead {
    /**
     * The app's own web view, so the server sees the same app and the same
     * signed-in person. No bridge answers in it.
     */
    val webView: WebView = Hotwire.config.makeCustomWebView(context)
    private val density = context.resources.displayMetrics.density
    override var url: String? = null
        private set
    override var page: PagerPage? = null
        private set
    override var isLoading = false
        private set(value) {
            val hasEnded = field && !value
            field = value
            if (hasEnded) onLoaded()
        }
    var onReady: () -> Unit = {}
    var onLoaded: () -> Unit = {}

    init {
        webView.webViewClient = object : WebViewClient() {
            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame && request.url.toString() == this@PagerNeighbour.url) isLoading = false
            }

            override fun onPageFinished(view: WebView, url: String?) {
                val asked = this@PagerNeighbour.url
                attributes { page -> ask(asked, Pager.prepareScript(page?.takeIf { it != "null" } ?: "{}"), Pager.ASKS) }
            }
        }
    }

    /**
     * Its JavaScript may not have started: until it has, the page can't say
     * what it was sent as, nor where a row is.
     */
    private fun ask(asked: String?, script: String, times: Int) {
        // Another page may have been asked of it meanwhile.
        if (asked != url || !webView.isAttachedToWindow) return
        webView.evaluateJavascript(script) { result ->
            if (asked != url) return@evaluateJavascript
            val answer = result?.takeIf { it != "null" }?.let(PagerPage::decode)
            if (answer == null) {
                isLoading = false
                return@evaluateJavascript
            }
            if (answer != page) {
                page = answer
                onReady()
            }
            // A web half from before this never says.
            if (answer.html != null || times == Pager.ASKS - Pager.PATIENCE) {
                isLoading = false
                reveal(asked)
            }
            if (answer.html == null && times > 1) webView.postDelayed({ ask(asked, script, times - 1) }, 50)
        }
    }

    /**
     * Seen once it is drawn, and where the page is: until then it may be the
     * page it had, or this one elsewhere. The answer comes after the ones
     * that scroll it.
     */
    private fun reveal(asked: String?) = webView.evaluateJavascript("null") {
        webView.postVisualStateCallback(0, object : WebView.VisualStateCallback() {
            override fun onComplete(requestId: Long) {
                if (asked == url) webView.alpha = 1f
            }
        })
    }

    override fun load(url: String) {
        this.url = url
        page = null
        isLoading = true
        // It still shows the page it had, which isn't this one.
        webView.alpha = 0f
        // What Turbo sends when it loads a page ahead. And not from the cache:
        // Chromium holds a request back there, for 20 seconds, while another
        // for the same page hasn't ended.
        webView.loadUrl(url, mapOf("X-Sec-Purpose" to "prefetch", "Cache-Control" to "no-cache"))
    }

    /** Scrolls it level with the page, or moves it down when it can't. */
    fun align(scroll: Float, top: Float) {
        // A shorter page than the one that shows can't be scrolled as far.
        val own = page?.top?.times(density) ?: top
        val most = page?.height?.let { max(0f, it * density - webView.height + top - own) } ?: scroll
        val place = Pager.placement(min(scroll, most), top, own)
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
