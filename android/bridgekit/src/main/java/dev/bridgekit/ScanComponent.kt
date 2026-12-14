package dev.bridgekit

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.core.content.ContextCompat
import androidx.fragment.app.Fragment
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The native half of "scan": a web button opens the camera, and the first
 * QR code or barcode read goes back to the page. The web half is
 * bridgekit--scan (rendered by Bridgekit::Scan); contract in
 * docs/components/scan.md.
 *
 * Web → native:
 *   "scan"  { formats: ["qr", "ean13", …], viewfinder? }  empty: every format;
 *           viewfinder: false (no frame) or { aspect, width, radius, color, dim, hint }
 * Native → web, the reply:
 *   { status: "scanned" | "cancelled" | "denied" | "unavailable", value?, format? }
 *
 * bridgekit's own camera screen ([ScannerSheet]): CameraX's preview full
 * screen, a fixed viewfinder frame to aim with (the camera around it dimmed,
 * only codes inside it read), and an outline on the code's four corners that
 * follows it and turns solid on the read, with a success haptic, a moment
 * before the screen closes. ML Kit reads the codes through Play services,
 * which downloads its model the first time. It needs CAMERA, which the app
 * declares; Android asks the first time, "denied" after a refusal.
 *
 * An app that doesn't declare CAMERA gets Google's code scanner instead
 * (Play services' own screen, no permission, no viewfinder), as before 0.13.
 * Without Play services, "unavailable". UPC-A is reported as EAN-13 with a
 * leading 0, as iOS reads it.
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
        val fragment = bridgeDelegate.destination.fragment
        val activity = fragment.activity as? ComponentActivity ?: return
        scanning = true

        fun answer(reply: Scan.Reply) {
            if (!scanning) return
            scanning = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }

        when {
            !Scan.declaresCamera(activity) -> scanWithGoogle(activity, request, ::answer)
            ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED ->
                open(fragment, request, ::answer)
            else -> PermissionPrompt.launch(activity, Manifest.permission.CAMERA, "bridgekit-scan") {
                val granted = ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
                if (granted && fragment.isAdded) open(fragment, request, ::answer) else answer(Scan.Reply("denied"))
            }
        }
    }

    /** bridgekit's camera screen, once Play services has (or is fetching) the reader. */
    private fun open(fragment: Fragment, request: ScanRequest, answer: (Scan.Reply) -> Unit) {
        val context = fragment.requireContext()
        val formats = Scan.formats(request.formats)
        val reader = BarcodeScanning.getClient(
            BarcodeScannerOptions.Builder().setBarcodeFormats(formats.first(), *formats.drop(1).toIntArray()).build()
        )
        val sheet = ScannerSheet()
        sheet.setup(reader, request.viewfinderOptions(), Scan.isLinearOnly(request.formats), answer)
        sheet.show(fragment.childFragmentManager, "bridgekit-scan")

        // The reader's module comes with Play services; ask for it now, so a
        // first scan waits for it on the camera screen instead of failing.
        val modules = ModuleInstall.getClient(context)
        modules.areModulesAvailable(reader)
            .addOnSuccessListener { response ->
                if (response.areModulesAvailable()) return@addOnSuccessListener
                modules.installModules(ModuleInstallRequest.newBuilder().addApi(reader).build())
                    .addOnFailureListener { error ->
                        Log.w(TAG, "scan: Play services couldn't install the reader", error)
                        sheet.finish(Scan.Reply("unavailable"))
                    }
            }
            .addOnFailureListener { error ->
                Log.w(TAG, "scan: no Play services for the reader", error)
                sheet.finish(Scan.Reply("unavailable"))
            }
    }

    /** Google's code scanner, for apps without CAMERA: its own screen and highlight. */
    private fun scanWithGoogle(activity: ComponentActivity, request: ScanRequest, answer: (Scan.Reply) -> Unit) {
        val formats = Scan.formats(request.formats)
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(formats.first(), *formats.drop(1).toIntArray())
            .enableAutoZoom()
            .build()
        val scanner = GmsBarcodeScanning.getClient(activity, options)
        // Ask Play services for the module now, so a first scan that finds it
        // missing still leaves it on its way.
        ModuleInstall.getClient(activity).installModules(ModuleInstallRequest.newBuilder().addApi(scanner).build())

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
internal data class ScanRequest(
    val formats: List<String> = emptyList(),
    /** false for no frame, an object of options, or left out for the default frame. */
    val viewfinder: JsonElement? = null
) {
    /** The frame to aim with; null for none (viewfinder: false). */
    fun viewfinderOptions(): Scan.ViewfinderOptions? = when (val value = viewfinder) {
        is JsonPrimitive -> if (value.booleanOrNull == false) null else Scan.ViewfinderOptions()
        is JsonObject -> try {
            Messages.json.decodeFromJsonElement(Scan.ViewfinderOptions.serializer(), value)
        } catch (error: IllegalArgumentException) {
            Scan.ViewfinderOptions()
        }
        else -> Scan.ViewfinderOptions()
    }
}

internal object Scan {
    @Serializable
    data class Reply(val status: String, val value: String? = null, val format: String? = null) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    /** The page's say over the viewfinder; null fields are bridgekit's own. */
    @Serializable
    data class ViewfinderOptions(
        val aspect: Double? = null,
        val width: Double? = null,
        val radius: Double? = null,
        val color: String? = null,
        val dim: Double? = null,
        val hint: String? = null
    ) {
        /** The corner marks' colour: #rgb or #rrggbb, else white. */
        val strokeColor: Int
            get() {
                val hex = color?.takeIf { it.startsWith("#") }?.drop(1)?.takeIf { it.length == 3 || it.length == 6 }
                return hex?.let(Bridgekit::hexColor) ?: WHITE
            }

        /** The corner radius in dp, 0 to 40. */
        val cornerRadius: Float get() = (radius ?: 18.0).coerceIn(0.0, 40.0).toFloat()

        /** How dark the camera around the frame is, 0 to 1. */
        val dimAlpha: Float get() = (dim ?: 0.45).coerceIn(0.0, 1.0).toFloat()

        val hintText: String? get() = hint?.trim()?.takeIf { it.isNotEmpty() }
    }

    /** A rectangle, in whatever unit the caller works in (no android.graphics on the JVM). */
    data class Frame(val left: Float, val top: Float, val width: Float, val height: Float) {
        val right: Float get() = left + width
        val bottom: Float get() = top + height
        fun contains(x: Float, y: Float) = x in left..right && y in top..bottom
    }

    private const val WHITE = -0x1 // 0xFFFFFFFF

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

    /** Formats read along one line, for which the viewfinder is wide. */
    val LINEAR = setOf("ean13", "ean8", "upce", "code128", "code39", "code93", "codabar", "itf")

    /** Whether every format asked for is a one-line barcode (none asked: no). */
    fun isLinearOnly(names: List<String>) = names.isNotEmpty() && names.all { it in LINEAR }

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

    /**
     * The viewfinder's frame in a screen of this size (dp): centred a little
     * above the middle, a square for 2D codes or a wide band for barcodes,
     * unless the page gave an aspect (width / height) or a width. As on iOS.
     */
    fun viewfinderFrame(width: Float, height: Float, wide: Boolean, aspect: Double? = null, preferredWidth: Double? = null): Frame {
        val ratio = (aspect ?: if (wide) 2.0 else 1.0).coerceIn(0.2, 5.0).toFloat()
        val wanted = preferredWidth?.coerceIn(80.0, 400.0)?.toFloat() ?: if (ratio > 1.2f) 340f else 260f
        // As wide as asked, inside the screen's sides, and not so tall it runs
        // off the screen either.
        val frameWidth = min(min(width - 64f, wanted), height * 0.6f * ratio).roundToInt().toFloat()
        val frameHeight = (frameWidth / ratio).roundToInt().toFloat()
        return Frame(
            ((width - frameWidth) / 2).roundToInt().toFloat(),
            ((height - frameHeight) / 2 - height * 0.05f).roundToInt().toFloat(),
            frameWidth,
            frameHeight
        )
    }

    /** Whether the app's manifest asks for CAMERA (else scan uses Google's code scanner). */
    fun declaresCamera(context: Context): Boolean = try {
        @Suppress("DEPRECATION")
        val info = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
        info.requestedPermissions?.contains(Manifest.permission.CAMERA) == true
    } catch (error: PackageManager.NameNotFoundException) {
        false
    }

    /** How long (ms) the outline stays on a read code before the screen closes. */
    const val HOLD_MILLIS = 450L
}
