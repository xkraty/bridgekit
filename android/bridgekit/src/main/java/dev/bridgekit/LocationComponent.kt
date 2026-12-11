package dev.bridgekit

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.util.Log
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import androidx.core.os.CancellationSignal
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "location": the phone's current position, once, for
 * a form. The web half is bridgekit--location (rendered by
 * Bridgekit::Location); contract in docs/components/location.md.
 *
 * Web → native:
 *   "locate"  { precise }
 * Native → web, the reply:
 *   { status: "located" | "denied" | "unavailable", latitude?, longitude?, accuracy? }
 *
 * Asks for ACCESS_FINE_LOCATION (with coarse, so the person can choose
 * approximate) or, when not precise, ACCESS_COARSE_LOCATION alone; the app's
 * manifest must declare them. Then LocationManagerCompat.getCurrentLocation
 * on the fused provider (Android 12+), else GPS or the network: no Play
 * services needed.
 */
class LocationComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var locating = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "locate" -> locate(Messages.decode(LocateRequest.serializer(), message.jsonData, "location") ?: LocateRequest(), message)
            else -> Log.w(TAG, "Unknown location event: ${message.event}")
        }
    }

    private fun locate(request: LocateRequest, message: Message) {
        fun answer(reply: Locate.Reply) {
            locating = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        if (locating) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        locating = true

        val wanted = Locate.permissions(request.precise)
        if (Locate.granted(activity) != null) return current(activity, ::answer)
        val launched = Results.launch(activity, "location", ActivityResultContracts.RequestMultiplePermissions(), wanted.toTypedArray()) {
            if (Locate.granted(activity) == null) answer(Locate.Reply("denied")) else current(activity, ::answer)
        }
        if (!launched) answer(Locate.Reply("denied"))
    }

    private fun current(context: Context, done: (Locate.Reply) -> Unit) {
        val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return done(Locate.Reply("unavailable"))
        val fine = Locate.granted(context) == Manifest.permission.ACCESS_FINE_LOCATION
        val provider = Locate.provider(Build.VERSION.SDK_INT, fine) { manager.isProviderEnabled(it) }
            ?: return done(Locate.Reply("unavailable"))
        try {
            LocationManagerCompat.getCurrentLocation(manager, provider, CancellationSignal(), ContextCompat.getMainExecutor(context)) { location ->
                done(location?.let(Locate::reply) ?: Locate.Reply("unavailable"))
            }
        } catch (error: SecurityException) {
            done(Locate.Reply("denied"))
        }
    }
}

@Serializable
internal data class LocateRequest(val precise: Boolean = true)

internal object Locate {
    @Serializable
    data class Reply(val status: String, val latitude: Double? = null, val longitude: Double? = null, val accuracy: Double? = null) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { explicitNulls = false }

    fun permissions(precise: Boolean): List<String> =
        if (precise) listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        else listOf(Manifest.permission.ACCESS_COARSE_LOCATION)

    /** The best location permission the app holds, or null. */
    fun granted(context: Context): String? = listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        .firstOrNull { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

    /** The fused provider where there is one, else GPS (precise) or the network, if on. */
    fun provider(sdk: Int, fine: Boolean, enabled: (String) -> Boolean): String? {
        val candidates = buildList {
            if (sdk >= 31) add(LocationManager.FUSED_PROVIDER)
            if (fine) add(LocationManager.GPS_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
        }
        return candidates.firstOrNull { runCatching { enabled(it) }.getOrDefault(false) }
    }

    fun reply(location: Location): Reply =
        Reply("located", location.latitude, location.longitude, if (location.hasAccuracy()) location.accuracy.toDouble() else null)
}
