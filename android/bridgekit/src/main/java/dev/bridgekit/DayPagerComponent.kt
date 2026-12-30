package dev.bridgekit

import android.annotation.SuppressLint
import android.content.Context
import android.util.Log
import android.view.HapticFeedbackConstants
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.core.view.updateLayoutParams
import androidx.recyclerview.widget.RecyclerView
import androidx.viewpager2.widget.ViewPager2
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.core.config.Hotwire
import dev.hotwire.navigation.destinations.HotwireDestination
import dev.hotwire.navigation.views.HotwireView
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.time.format.DateTimeParseException
import java.time.temporal.ChronoUnit
import kotlin.math.abs

/**
 * The native half of "day-pager": days to swipe between, as native pages
 * under a header the page draws. The web half is bridgekit--day-pager (its
 * data written by Bridgekit::DayPager); contract in docs/components/day-pager.md.
 *
 * Web → native:
 *   "connect"    { date, url, top }  url has {date} where the day goes
 *   "layout"     { top }
 *   "show"       { date }
 *   "disconnect"
 * Native → web, as the reply to "connect", for every day that settles:
 *   { date }
 *
 * A ViewPager2 of web views over the page's own, from `top` down. The days
 * outlive a reload of the page: "disconnect" takes them off only when no
 * "connect" follows. A page that connects again, or comes back from another
 * screen, gets the day that was on screen, and the days load again in place.
 */
class DayPagerComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    @Serializable
    internal data class Connect(val date: String, val url: String, val top: Double)

    @Serializable
    private data class Layout(val top: Double)

    @Serializable
    private data class Day(val date: String)

    private var pager: DayPagerView? = null
    private var date: String? = null
    private val leave = Runnable { remove() }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> message.data<Connect>()?.let(::connect)
            "layout" -> message.data<Layout>()?.let { pager?.place(it.top) }
            "show" -> message.data<Day>()?.let { pager?.go(it.date) }
            "disconnect" -> pager?.postDelayed(leave, GRACE)
            else -> Log.w(TAG, "Unknown day-pager event: ${message.event}")
        }
    }

    private fun connect(data: Connect) {
        val host = bridgeDelegate.destination.fragment.view?.findViewById<HotwireView>(dev.hotwire.navigation.R.id.hotwire_view) ?: return
        val start = DayPagerDates.parse(date ?: data.date) ?: return
        val current = pager

        if (current != null && current.parent === host) {
            current.removeCallbacks(leave)
            current.place(data.top)
            current.show(data.url)
        } else {
            remove()
            pager = DayPagerView(host.context, data.url, start, ::settled) { bridgeDelegate.destination.navigator.route(it) }.also {
                it.background = host.background ?: bridgeDelegate.destination.fragment.activity?.window?.decorView?.background
                // Under the progress, screenshot and error views.
                host.addView(it, 1, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
                it.place(data.top)
            }
        }
        date = pager?.date?.toString()
        date?.let { replyTo("connect", Day(it)) }
    }

    private fun settled(day: String) {
        date = day
        replyTo("connect", Day(day))
    }

    private fun remove() {
        pager?.let {
            it.removeCallbacks(leave)
            (it.parent as? ViewGroup)?.removeView(it)
        }
        pager = null
    }

    private companion object {
        /** How long a page may take to come back before its days go, in ms. */
        const val GRACE = 1000L
    }
}

internal object DayPagerDates {
    fun parse(text: String): LocalDate? = try {
        LocalDate.parse(text)
    } catch (_: DateTimeParseException) {
        null
    }

    /** The day's page: the date in place of {date}. */
    fun url(template: String, date: LocalDate): String = template.replace("{date}", date.toString())
}

@SuppressLint("ViewConstructor")
internal class DayPagerView(
    context: Context,
    private var template: String,
    start: LocalDate,
    private val onSettle: (String) -> Unit,
    private val onVisit: (String) -> Unit
) : FrameLayout(context) {

    var date: LocalDate = start
        private set

    /** The day at the middle of the pager's items: a swipe is a scroll from it. */
    private var anchor = start
    private val pages = ViewPager2(context)
    private val adapter = Adapter()

    init {
        pages.adapter = adapter
        pages.offscreenPageLimit = 1
        pages.setCurrentItem(CENTRE, false)
        pages.registerOnPageChangeCallback(object : ViewPager2.OnPageChangeCallback() {
            override fun onPageScrollStateChanged(state: Int) {
                if (state == ViewPager2.SCROLL_STATE_DRAGGING) matchTime()
                if (state == ViewPager2.SCROLL_STATE_IDLE) settle()
            }
        })
        addView(pages, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    /** Down from [top], in CSS pixels, which are dp. */
    fun place(top: Double) {
        updateLayoutParams<MarginLayoutParams> { topMargin = (top * resources.displayMetrics.density).toInt() }
    }

    /** The page connected again: the same days in place, or another address's. */
    fun show(template: String) {
        this.template = template
        adapter.reload()
    }

    fun go(target: String) {
        val day = DayPagerDates.parse(target) ?: return
        if (day == date) return
        val steps = ChronoUnit.DAYS.between(anchor, day)
        // A long way off the days between would only flicker past.
        val near = abs(ChronoUnit.DAYS.between(date, day)) <= 1
        date = day
        if (abs(steps) < CENTRE) {
            pages.setCurrentItem(CENTRE + steps.toInt(), near)
        }
        onSettle(day.toString())
    }

    private fun settle() {
        val settled = dateAt(pages.currentItem)
        if (settled == date) return
        date = settled
        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        onSettle(settled.toString())
    }

    private fun dateAt(position: Int): LocalDate = anchor.plusDays((position - CENTRE).toLong())

    /** The days beside this one open at the time it shows. */
    private fun matchTime() {
        val shown = attached()
        val middle = shown.firstOrNull { it.adapterPosition == pages.currentItem } ?: return
        middle.page.webView.evaluateJavascript(DayPagerScript.MINUTE) { result ->
            val minute = result?.toDoubleOrNull()?.toInt() ?: return@evaluateJavascript
            shown.filter { it !== middle }.forEach { it.page.webView.evaluateJavascript(DayPagerScript.scrollTo(minute), null) }
        }
    }

    private fun attached(): List<Holder> {
        val list = pages.getChildAt(0) as? RecyclerView ?: return emptyList()
        return (0 until list.childCount).mapNotNull { list.getChildViewHolder(list.getChildAt(it)) as? Holder }
    }

    private class Holder(val page: DayPageView) : RecyclerView.ViewHolder(page)

    private inner class Adapter : RecyclerView.Adapter<Holder>() {
        /** Moves on when every day must load again, even at the same address. */
        private var generation = 0

        override fun getItemCount() = CENTRE * 2

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int) = Holder(
            DayPageView(parent.context) { url -> visit(url) }.apply {
                layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            }
        )

        override fun onBindViewHolder(holder: Holder, position: Int) {
            holder.page.load(DayPagerDates.url(template, dateAt(position)), generation)
        }

        fun reload() {
            generation += 1
            notifyItemRangeChanged(0, itemCount, Unit)
        }
    }

    /** A link, or a form's redirect, in a day: back on a day it is that day again. */
    private fun visit(url: String) {
        if (attached().any { it.page.url == url }) adapter.reload() else onVisit(url)
    }

    private companion object {
        /** Half the days there are to swipe: some 130 years either way. */
        const val CENTRE = 50_000
    }
}

/** One day in a web view of its own: the Navigator's can only be in one place. */
@SuppressLint("ViewConstructor", "SetJavaScriptEnabled")
internal class DayPageView(context: Context, private val onVisit: (String) -> Unit) : FrameLayout(context) {
    val webView = WebView(context)

    var url: String? = null
        private set
    private var generation = 0

    init {
        webView.setBackgroundColor(android.graphics.Color.TRANSPARENT)
        webView.settings.javaScriptEnabled = true
        webView.settings.domStorageEnabled = true
        webView.settings.userAgentString = Hotwire.config.userAgentWithWebViewDefault(context)
        webView.addJavascriptInterface(Bridge(), "BridgekitDayPager")
        webView.webViewClient = object : WebViewClient() {
            override fun onPageCommitVisible(view: WebView, url: String) {
                view.animate().alpha(1f).setDuration(FADE)
            }

            override fun onPageFinished(view: WebView, url: String) {
                view.evaluateJavascript(DayPagerScript.PAGE, null)
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (!request.isForMainFrame || request.url.toString() == url) return false
                onVisit(request.url.toString())
                return true
            }
        }
        addView(webView, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    /** At the same address only when [generation] moved on, and then morphed in place. */
    fun load(address: String, generation: Int) {
        val again = address == url
        if (again && generation == this.generation) return
        url = address
        this.generation = generation
        if (!again) {
            // A recycled page still shows its last day until this one draws.
            webView.animate().cancel()
            webView.alpha = 0f
            return webView.loadUrl(address)
        }

        webView.evaluateJavascript(DayPagerScript.REFRESH) { if (it != "true") webView.loadUrl(address) }
    }

    private companion object {
        const val FADE = 120L
    }

    /** Called off the main thread, by [DayPagerScript.PAGE]. */
    private inner class Bridge {
        @JavascriptInterface
        fun visit(address: String) {
            post { onVisit(address) }
        }
    }
}

/** What the pager asks a day's page. */
internal object DayPagerScript {
    private const val ROWS = """[...document.querySelectorAll("[data-day-pager-minute]")]"""

    /** Opens the day where it says, and hands its Turbo visits to the app. */
    val PAGE = """
        (() => {
          if (window.bridgekitDayPager) return
          window.bridgekitDayPager = { refreshing: false }
          document.addEventListener("turbo:before-visit", (event) => {
            if (window.bridgekitDayPager.refreshing) { window.bridgekitDayPager.refreshing = false; return }
            event.preventDefault()
            BridgekitDayPager.visit(event.detail.url)
          })
          const row = document.querySelector("[data-day-pager-start]")
          if (row) window.scrollTo(0, Math.max(0, row.getBoundingClientRect().top + window.scrollY - (parseFloat(getComputedStyle(row).scrollMarginTop) || 0)))
        })()
    """.trimIndent()

    val REFRESH = """
        (() => {
          if (!window.Turbo || !window.bridgekitDayPager) return false
          window.bridgekitDayPager.refreshing = true
          Turbo.visit(location.href, { action: "replace" })
          return true
        })()
    """.trimIndent()

    val MINUTE = """
        (() => { const row = $ROWS.find((row) => row.getBoundingClientRect().bottom - (parseFloat(getComputedStyle(row).scrollMarginTop) || 0) > 8); return row ? Number(row.dataset.dayPagerMinute) : null })()
    """.trimIndent()

    fun scrollTo(minute: Int) = """
        (() => { const row = $ROWS.findLast((row) => Number(row.dataset.dayPagerMinute) <= $minute); if (row) window.scrollTo(0, Math.max(0, row.getBoundingClientRect().top + window.scrollY - (parseFloat(getComputedStyle(row).scrollMarginTop) || 0))) })()
    """.trimIndent()
}
