package dev.bridgekit

import android.app.Activity
import android.content.ContentResolver
import android.net.Uri
import android.util.Base64
import android.util.Log
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.mlkit.vision.documentscanner.GmsDocumentScanner
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.util.concurrent.Executors
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "document-scan": ML Kit's document scanner (edges
 * found, perspective fixed, several pages), its pages handed to the page as
 * one PDF or as JPEGs. The web half is bridgekit--document-scan (rendered
 * by Bridgekit::DocumentScan); contract in docs/components/document-scan.md.
 *
 * Web → native:
 *   "scan"  { format: "pdf" | "jpeg", filename }
 * Native → web, the reply:
 *   { status: "scanned" | "cancelled" | "denied" | "unavailable",
 *     files?: [{ name, type, data }], pages? }  data in base64
 *
 * The scanner is Play services' own screen, so the app needs no CAMERA
 * permission. Without Play services, or before its module downloads,
 * "unavailable".
 */
class DocumentScanComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var scanning = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "scan" -> scan(Messages.decode(DocumentScanRequest.serializer(), message.jsonData, "document-scan") ?: DocumentScanRequest(), message)
            else -> Log.w(TAG, "Unknown document-scan event: ${message.event}")
        }
    }

    private fun scan(request: DocumentScanRequest, message: Message) {
        fun answer(reply: DocumentScan.Reply) {
            scanning = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        if (scanning) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        scanning = true
        val jpeg = request.format == "jpeg"
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(true)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .setResultFormats(if (jpeg) GmsDocumentScannerOptions.RESULT_FORMAT_JPEG else GmsDocumentScannerOptions.RESULT_FORMAT_PDF)
            .build()
        val scanner: GmsDocumentScanner = GmsDocumentScanning.getClient(options)

        scanner.getStartScanIntent(activity)
            .addOnSuccessListener { sender ->
                val launched = Results.launch(activity, "document-scan", ActivityResultContracts.StartIntentSenderForResult(),
                                              IntentSenderRequest.Builder(sender).build()) { result ->
                    val scan = GmsDocumentScanningResult.fromActivityResultIntent(result.data)
                    if (result.resultCode != Activity.RESULT_OK || scan == null) return@launch answer(DocumentScan.Reply("cancelled"))
                    val uris = if (jpeg) scan.pages.orEmpty().map { it.imageUri } else listOfNotNull(scan.pdf?.uri)
                    val pages = scan.pdf?.pageCount ?: scan.pages?.size ?: uris.size
                    val resolver = activity.contentResolver
                    // Off the main thread: a PDF of many pages is megabytes of base64.
                    background.execute {
                        val reply = DocumentScan.reply(uris.map { read(resolver, it) }, request, pages)
                        activity.runOnUiThread { answer(reply) }
                    }
                }
                if (!launched) answer(DocumentScan.Reply("unavailable"))
            }
            .addOnFailureListener { error ->
                Log.w(TAG, "document-scan: the scanner isn't available", error)
                answer(DocumentScan.Reply("unavailable"))
            }
    }

    private fun read(resolver: ContentResolver, uri: Uri): ByteArray? = try {
        resolver.openInputStream(uri)?.use { it.readBytes() }
    } catch (error: Exception) {
        Log.w(TAG, "document-scan: unreadable page $uri", error)
        null
    }

    private companion object {
        val background = Executors.newSingleThreadExecutor()
    }
}

@Serializable
internal data class DocumentScanRequest(val format: String = "pdf", val filename: String = "scan")

internal object DocumentScan {
    @Serializable
    data class File(val name: String, val type: String, val data: String)

    @Serializable
    data class Reply(val status: String, val files: List<File>? = null, val pages: Int? = null) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { explicitNulls = false }

    /** The reply for the files read (null: unreadable), named as iOS names them. */
    fun reply(files: List<ByteArray?>, request: DocumentScanRequest, pages: Int, encode: (ByteArray) -> String = ::base64): Reply {
        val read = files.filterNotNull()
        if (read.isEmpty()) return Reply("unavailable")
        val name = request.filename.trim().ifEmpty { "scan" }
        if (request.format == "jpeg") {
            return Reply("scanned", read.mapIndexed { index, bytes ->
                File(if (read.size == 1) "$name.jpg" else "$name-${index + 1}.jpg", "image/jpeg", encode(bytes))
            }, read.size)
        }
        return Reply("scanned", listOf(File("$name.pdf", "application/pdf", encode(read.first()))), pages)
    }

    private fun base64(bytes: ByteArray): String = Base64.encodeToString(bytes, Base64.NO_WRAP)
}
