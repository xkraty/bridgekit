package dev.bridgekit

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.util.Log
import android.webkit.CookieManager
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import android.webkit.WebSettings
import androidx.core.content.FileProvider
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.Executors
import kotlinx.serialization.Serializable

/**
 * The native half of "preview": a link to a file opens in the viewer the
 * person picks (a PDF reader, Drive, Gallery), from which it can be saved
 * and shared. The web half is bridgekit--preview (put on a link by
 * Bridgekit::Preview.data); contract in docs/components/preview.md.
 *
 * Web → native:
 *   "open"  { url, filename? }
 * Native → web, the reply:
 *   { status: "shown" | "failed" }
 *
 * The file is downloaded with the WebView's cookies for its URL, into the
 * cache (bridgekit-preview/, emptied before each download), and handed on
 * through bridgekit's FileProvider with a read grant.
 */
class PreviewComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var downloading = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "open" -> Messages.decode(PreviewRequest.serializer(), message.jsonData, "preview")?.let { open(it, message) }
            else -> Log.w(TAG, "Unknown preview event: ${message.event}")
        }
    }

    private fun open(request: PreviewRequest, message: Message) {
        fun answer(status: String) {
            downloading = false
            replyWith(message.replacing(jsonData = """{"status":"$status"}"""))
        }
        if (downloading) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        if (!request.url.startsWith("https://") && !request.url.startsWith("http://")) return answer("failed")
        downloading = true
        val cookies = CookieManager.getInstance().getCookie(request.url)
        val userAgent = WebSettings.getDefaultUserAgent(activity)

        background.execute {
            val file = Preview.download(activity, request, cookies, userAgent)
            activity.runOnUiThread {
                if (file == null) return@runOnUiThread answer("failed")
                answer(if (show(activity, file)) "shown" else "failed")
            }
        }
    }

    private fun show(context: Context, file: Preview.Downloaded): Boolean {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.bridgekit.files", file.file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, file.type)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            context.startActivity(Intent.createChooser(intent, file.file.name).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            true
        } catch (error: ActivityNotFoundException) {
            Log.w(TAG, "preview: nothing opens ${file.type}", error)
            false
        }
    }

    private companion object {
        val background = Executors.newSingleThreadExecutor()
    }
}

/** bridgekit's own provider class, so it never clashes with the app's FileProvider. */
class BridgekitFileProvider : FileProvider()

@Serializable
internal data class PreviewRequest(val url: String, val filename: String? = null)

internal object Preview {
    class Downloaded(val file: File, val type: String)

    fun download(context: Context, request: PreviewRequest, cookies: String?, userAgent: String?): Downloaded? {
        val folder = File(context.cacheDir, "bridgekit-preview")
        folder.deleteRecursively()
        val connection = URL(request.url).openConnection() as HttpURLConnection
        return try {
            cookies?.let { connection.setRequestProperty("Cookie", it) }
            userAgent?.let { connection.setRequestProperty("User-Agent", it) }
            connection.instanceFollowRedirects = true
            if (connection.responseCode !in 200..299) {
                Log.w(TAG, "preview: the server answered ${connection.responseCode}")
                return null
            }
            val type = connection.contentType?.substringBefore(";")?.trim()?.lowercase()
            val name = filename(request.filename,
                                URLUtil.guessFileName(request.url, connection.getHeaderField("Content-Disposition"), type))
            val file = File(File(folder, UUID.randomUUID().toString()).apply { mkdirs() }, name)
            connection.inputStream.use { input -> file.outputStream().use { input.copyTo(it) } }
            Downloaded(file, mimeType(type, name))
        } catch (error: Exception) {
            Log.w(TAG, "preview: the download failed", error)
            null
        } finally {
            connection.disconnect()
        }
    }

    /** The page's name, else the server's, with path separators and leading dots taken out. */
    fun filename(requested: String?, suggested: String): String {
        val name = listOf(requested, suggested).mapNotNull { it?.trim() }.firstOrNull { it.isNotEmpty() }.orEmpty()
        return name.replace("/", "-").replace(":", "-").trim('.').ifEmpty { "file" }
    }

    /** The server's type, unless it is the generic one: then the extension's. */
    fun mimeType(type: String?, name: String, fromExtension: (String) -> String? = { MimeTypeMap.getSingleton().getMimeTypeFromExtension(it) }): String {
        if (!type.isNullOrEmpty() && type != "application/octet-stream") return type
        return fromExtension(name.substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"
    }
}
