package dev.bridgekit

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.LruCache
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.appcompat.widget.Toolbar
import com.google.android.material.appbar.MaterialToolbar
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The native half of "logo": an image in place of the toolbar's title. The
 * web half is bridgekit--logo (rendered by Bridgekit::Logo); contract in
 * docs/components/logo.md.
 *
 * Web → native:
 *   "connect"    { light, dark, label? }  absolute URLs of raster images
 *   "disconnect" put the plain title back
 * No reply.
 *
 * An ImageView 30 dp tall (at most 200 dp wide) where the title is:
 * start-aligned, or centred when the MaterialToolbar centres its title. The
 * title's own view is hidden meanwhile, and the label (else the title) is
 * what TalkBack reads. The dark image when the configuration is night; a
 * theme switch recreates the activity, so the page connects again. The
 * plain title stays until the image arrives, and for good if it can't be
 * loaded. Images are downloaded once per process into an in-memory cache.
 * Showing the same logo twice is a no-op, and it doesn't outlive the page
 * that sent it (see [ShownPage]).
 */
class LogoComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: LogoRequest? = null
    private var imageView: ImageView? = null
    private var hiddenTitle: TextView? = null
    private val page = ShownPage("bridgekit--logo")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> LogoRequest.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown logo event: ${message.event}")
        }
    }

    private fun show(request: LogoRequest, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        if (request == shown && (imageView == null || imageView?.parent === toolbar)) {
            page.shown(url)
            return
        }
        remove()
        shown = request
        page.shown(url)

        val night = (toolbar.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        LogoImages.load(request.url(night)) { bitmap ->
            if (bitmap != null && shown == request) install(toolbar, bitmap, request.label)
        }
    }

    private fun install(toolbar: Toolbar, bitmap: Bitmap, label: String?) {
        if (bridgeDelegate.destination.toolbarForNavigation() !== toolbar) return
        val density = toolbar.resources.displayMetrics.density
        val size = LogoSize.of(bitmap.width, bitmap.height, heightPx = (HEIGHT_DP * density).roundToInt(), maxWidthPx = (MAX_WIDTH_DP * density).roundToInt())

        // Hidden, not cleared: the title stays the screen's name for the back
        // stack and is what TalkBack falls back to.
        val title = ToolbarTitle.find(toolbar)
        val centred = (toolbar as? MaterialToolbar)?.isTitleCentered == true
        val view = ImageView(toolbar.context).apply {
            setImageBitmap(bitmap)
            scaleType = ImageView.ScaleType.FIT_CENTER
            contentDescription = label ?: toolbar.title
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
        }
        toolbar.addView(view, Toolbar.LayoutParams(size.width, size.height, if (centred) Gravity.CENTER else Gravity.START or Gravity.CENTER_VERTICAL))
        title?.visibility = View.GONE

        imageView = view
        hiddenTitle = title
    }

    private fun remove() {
        imageView?.let { (it.parent as? ViewGroup)?.removeView(it) }
        hiddenTitle?.visibility = View.VISIBLE
        imageView = null
        hiddenTitle = null
        shown = null
        page.removed()
    }

    private companion object {
        const val HEIGHT_DP = 30
        const val MAX_WIDTH_DP = 200
    }
}

/** The logo's size in px: the height given, the width by aspect ratio, capped. */
internal data class LogoSize(val width: Int, val height: Int) {
    companion object {
        fun of(imageWidth: Int, imageHeight: Int, heightPx: Int, maxWidthPx: Int): LogoSize {
            if (imageWidth <= 0 || imageHeight <= 0) return LogoSize(heightPx, heightPx)
            val width = (heightPx.toFloat() * imageWidth / imageHeight).roundToInt()
            return LogoSize(min(width, maxWidthPx), heightPx)
        }
    }
}

/**
 * Logo bitmaps by URL, for the process's life, downloaded off the main
 * thread. Fingerprinted asset URLs change when the image does, so nothing
 * needs invalidating.
 */
internal object LogoImages {
    private val cache = object : LruCache<String, Bitmap>(4 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Calls [done] on the main thread with the bitmap, or null if it can't be loaded. */
    fun load(url: String, done: (Bitmap?) -> Unit) {
        cache.get(url)?.let {
            done(it)
            return
        }
        executor.execute {
            val bitmap = try {
                (URL(url).openConnection() as HttpURLConnection).run {
                    connectTimeout = 10_000
                    readTimeout = 10_000
                    try {
                        if (responseCode in 200..299) inputStream.use(BitmapFactory::decodeStream) else null
                    } finally {
                        disconnect()
                    }
                }
            } catch (error: Exception) {
                Log.w(TAG, "logo: couldn't load $url", error)
                null
            }
            bitmap?.let { cache.put(url, it) }
            main.post { done(bitmap) }
        }
    }
}
