package dev.bridgekit

import android.webkit.WebView
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The page a toolbar decoration (title-menu's arrow, segments' buttons) was
 * shown for, so the decoration can't outlive it.
 *
 * Hotwire Native Android hands a destination's components every message
 * from the page its WebView shows, not only from the destination's own
 * page. Right after a screen takes over the shared WebView, the previous
 * page still shows and can still talk to it (it does when the bridge
 * reloads on attach: its components connect again). If the new screen then
 * cold-boots its own page, nothing ever sends "disconnect": the bridge
 * resets, the components stay. The previous page's title menu would stay
 * on the new screen's toolbar.
 *
 * So a decoration remembers the URL of the page that asked for it, and after
 * every visit its destination finishes, cold boots included, it is checked
 * against the page the WebView shows. The same page keeps it. Another page
 * keeps it only if that page has the component's element too: the same
 * document after a history.replaceState, or a new page whose own "connect"
 * replaces it anyway. Otherwise it goes.
 *
 * The URL is the page's, not the destination's location: a redirect keeps
 * the location and changes the page, so comparing with the location would
 * drop every redirected page's decoration. The #fragment is ignored, an
 * anchor is the same page.
 *
 * [controller] is the web half's Stimulus identifier, to look for its
 * element.
 */
internal class ShownPage(controller: String) {
    private var url: String? = null

    /** The element check, run in the page; evaluates to true or false. */
    val script = """document.querySelector('[data-controller~="$controller"]') !== null"""

    /** A decoration is showing for the page at [url] (a message's metadata.url). */
    fun shown(url: String?) {
        this.url = url?.let(::page)
    }

    /** The decoration is gone. */
    fun removed() {
        url = null
    }

    /**
     * A visit finished. [pageUrl] reads the URL the WebView shows now,
     * [evaluate] runs a script in its page and calls back with the result
     * as JSON, and [remove] takes the decoration off.
     */
    fun visitFinished(pageUrl: () -> String?, evaluate: (String, (String?) -> Unit) -> Unit, remove: () -> Unit) {
        if (!elsewhere(pageUrl())) return
        evaluate(script) { result ->
            // A "connect" may have come in meanwhile, from the page now shown.
            if (result != "true" && elsewhere(pageUrl())) remove()
        }
    }

    private fun elsewhere(current: String?): Boolean {
        val shown = url ?: return false
        val now = current?.let(::page) ?: return false
        return shown != now
    }

    private fun page(url: String) = url.substringBefore('#')
}

/**
 * Checks [page] after every visit [this] destination finishes, cold boots
 * included; a stale decoration goes through [remove]. Hotwire sets the
 * destination's title at that moment, even to the same title, so the title
 * is the signal. Observed for the fragment's life, which is the components'.
 */
internal fun HotwireDestination.checkAfterEachVisit(page: ShownPage, remove: () -> Unit) {
    fragmentViewModel.title.observe(fragment) {
        val webView: WebView = navigator.session.webView
        page.visitFinished(
            pageUrl = { webView.url },
            evaluate = { script, callback -> webView.evaluateJavascript(script, callback) },
            remove = remove
        )
    }
}
