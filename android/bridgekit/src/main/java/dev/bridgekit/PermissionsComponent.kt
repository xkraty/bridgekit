package dev.bridgekit

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleInitializer
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.startup.AppInitializer
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "permissions": what the person allowed the app, for a
 * settings screen, and the way to the app's page in Settings. The web half
 * is bridgekit--permissions (rendered by Bridgekit::Permissions); contract
 * in docs/components/permissions.md.
 *
 * Web → native:
 *   "connect"     {}  answered now and each time the app comes back to the foreground
 *   "settings"    {}  opens the app's page in Settings
 *   "disconnect"  {}  no more answers
 * Native → web, the reply to "connect":
 *   { notifications, contacts, camera, location }, each
 *   "granted" | "limited" | "denied" | "undetermined"
 *
 * Reads only, no prompt. Android doesn't say whether a permission was ever
 * asked, so "denied" means asked and refused as far as the app can tell: a
 * refusal Android may still ask about again (its "rationale"), or a
 * permission the manifest doesn't declare; notifications also remember
 * bridgekit's own prompt (push).
 * bridgekit's own prompts (push, contacts) are remembered, so a "don't ask
 * again" there reads "denied". A prompt of the app's own (the camera for a
 * file input, the web view's location) is unknown to bridgekit: the app calls
 * Bridgekit.permissionAsked(context, permission) when it asks, or a "don't ask
 * again" there reads "undetermined".
 */
class PermissionsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var observer: DefaultLifecycleObserver? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> if (observer == null) watch() else answer()
            "settings" -> bridgeDelegate.destination.fragment.activity?.let(Permissions::openSettings)
            "disconnect" -> stop()
            else -> Log.w(TAG, "Unknown permissions event: ${message.event}")
        }
    }

    /** Answers again whenever the app comes back, from Settings or anywhere. */
    private fun watch() {
        if (observer != null) return
        val observer = object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = answer()
        }
        this.observer = observer
        // As in AppLock: some apps remove androidx.startup's provider.
        bridgeDelegate.destination.fragment.context?.let {
            AppInitializer.getInstance(it).initializeComponent(ProcessLifecycleInitializer::class.java)
        }
        // A started process calls onStart at once, which is the first answer.
        ProcessLifecycleOwner.get().lifecycle.addObserver(observer)
    }

    private fun stop() {
        observer?.let { ProcessLifecycleOwner.get().lifecycle.removeObserver(it) }
        observer = null
    }

    private fun answer() {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        replyTo("connect", Permissions.status(activity).toJson())
    }
}

internal object Permissions {
    @Serializable
    data class Status(val notifications: String, val contacts: String, val camera: String, val location: String) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { encodeDefaults = true }

    fun status(activity: Activity): Status {
        fun read(permission: String) = Read(
            declared = declared(activity, permission),
            granted = ContextCompat.checkSelfPermission(activity, permission) == PackageManager.PERMISSION_GRANTED,
            rationale = ActivityCompat.shouldShowRequestPermissionRationale(activity, permission),
            asked = asked(activity, permission)
        )
        return Status(
            notifications = Push.authorization(activity),
            contacts = status(read(Manifest.permission.READ_CONTACTS)),
            camera = status(read(Manifest.permission.CAMERA)),
            location = location(fine = read(Manifest.permission.ACCESS_FINE_LOCATION),
                                coarse = read(Manifest.permission.ACCESS_COARSE_LOCATION))
        )
    }

    /** What Android says about one permission. */
    data class Read(val declared: Boolean, val granted: Boolean, val rationale: Boolean, val asked: Boolean = false)

    fun status(read: Read): String = when {
        read.granted -> "granted"
        !read.declared || read.rationale || read.asked -> "denied"
        else -> "undetermined"
    }

    /** Coarse location alone is "limited", as an approximate location is on iOS. */
    fun location(fine: Read, coarse: Read): String = when {
        fine.granted -> "granted"
        coarse.granted -> "limited"
        else -> status(if (fine.declared) fine else coarse)
    }

    private fun declared(context: Context, permission: String): Boolean = try {
        @Suppress("DEPRECATION")
        context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
            .requestedPermissions?.contains(permission) == true
    } catch (error: PackageManager.NameNotFoundException) {
        false
    }

    /** The app's own page in Settings, where its permissions and notifications are. */
    /** A prompt for [permission] was shown: from now on, not granted reads "denied". */
    fun noteAsked(context: Context, permission: String) {
        context.permissionPreferences().edit().putBoolean(permission, true).apply()
    }

    fun asked(context: Context, permission: String): Boolean =
        context.permissionPreferences().getBoolean(permission, false)

    fun openSettings(activity: Activity) {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        try {
            activity.startActivity(intent)
        } catch (error: android.content.ActivityNotFoundException) {
            Log.w(TAG, "No app settings screen", error)
        }
    }
}
