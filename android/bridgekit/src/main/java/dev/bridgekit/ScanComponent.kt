package dev.bridgekit

import android.util.Log
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "scan": a web button opens the camera, and the first
 * QR code or barcode read goes back to the page. The web half is
 * bridgekit--scan (rendered by Bridgekit::Scan); contract in
 * docs/components/scan.md.
 *
 * Web → native:
 *   "scan"  { formats: ["qr", "ean13", …] }  empty: every format
 * Native → web, the reply:
 *   { status: "scanned" | "cancelled" | "denied" | "unavailable", value?, format? }
 *
 * Google's code scanner (ML Kit through Play services): its own camera
 * screen, so the app needs no CAMERA permission. Its module downloads the
 * first time; until then, and without Play services, "unavailable".
 * UPC-A is reported as EAN-13 with a leading 0, as iOS reads it.
 */
class ScanComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var scanning = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "scan" -> scan(Messages.decode(ScanRequest.serializer(), message.jsonData, "scan") ?: ScanRequest(), message)
            else -> Log.w(TAG, "Unknown scan event: ${message.event}")
        }
    }

    private fun scan(request: ScanRequest, message: Message) {
        if (scanning) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        scanning = true
        val formats = Scan.formats(request.formats)
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(formats.first(), *formats.drop(1).toIntArray())
            .enableAutoZoom()
            .build()
        val scanner = GmsBarcodeScanning.getClient(activity, options)
        // Ask Play services for the module now, so a first scan that finds it
        // missing still leaves it on its way.
        ModuleInstall.getClient(activity).installModules(
            com.google.android.gms.common.moduleinstall.ModuleInstallRequest.newBuilder().addApi(scanner).build()
        )

        fun answer(reply: Scan.Reply) {
            scanning = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        scanner.startScan()
            .addOnSuccessListener { barcode -> answer(Scan.reply(barcode.rawValue, barcode.format)) }
            .addOnCanceledListener { answer(Scan.Reply("cancelled")) }
            .addOnFailureListener { error ->
                Log.w(TAG, "scan: the scanner failed", error)
                val cancelled = (error as? MlKitException)?.errorCode == MlKitException.CANCELLED
                answer(Scan.Reply(if (cancelled) "cancelled" else "unavailable"))
            }
    }
}

@Serializable
internal data class ScanRequest(val formats: List<String> = emptyList())

internal object Scan {
    @Serializable
    data class Reply(val status: String, val value: String? = null, val format: String? = null) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { explicitNulls = false }

    /** Each format's ML Kit constants: the first is the one it is named for. */
    val FORMATS: Map<String, List<Int>> = linkedMapOf(
        "qr" to listOf(Barcode.FORMAT_QR_CODE),
        "aztec" to listOf(Barcode.FORMAT_AZTEC),
        "datamatrix" to listOf(Barcode.FORMAT_DATA_MATRIX),
        "pdf417" to listOf(Barcode.FORMAT_PDF417),
        "ean13" to listOf(Barcode.FORMAT_EAN_13, Barcode.FORMAT_UPC_A),
        "ean8" to listOf(Barcode.FORMAT_EAN_8),
        "upce" to listOf(Barcode.FORMAT_UPC_E),
        "code128" to listOf(Barcode.FORMAT_CODE_128),
        "code39" to listOf(Barcode.FORMAT_CODE_39),
        "code93" to listOf(Barcode.FORMAT_CODE_93),
        "codabar" to listOf(Barcode.FORMAT_CODABAR),
        "itf" to listOf(Barcode.FORMAT_ITF)
    )

    /** What to read; every format for none. */
    fun formats(names: List<String>): List<Int> {
        val wanted = FORMATS.filterKeys { names.isEmpty() || it in names }.values.flatten()
        return wanted.ifEmpty { listOf(Barcode.FORMAT_ALL_FORMATS) }
    }

    fun formatName(format: Int): String? = FORMATS.entries.firstOrNull { format in it.value }?.key

    fun reply(value: String?, format: Int): Reply {
        if (value.isNullOrEmpty()) return Reply("unavailable")
        // UPC-A is EAN-13 with a leading 0, as iOS reads it.
        val read = if (format == Barcode.FORMAT_UPC_A && value.length == 12) "0$value" else value
        return Reply("scanned", read, formatName(format))
    }
}
