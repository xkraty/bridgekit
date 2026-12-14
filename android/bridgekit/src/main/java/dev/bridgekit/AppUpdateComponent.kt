package dev.bridgekit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "app-update": the app's version for the page, and an
 * update from Google Play. The web half is bridgekit--app-update
 * (rendered by Bridgekit::AppUpdate); contract in docs/components/app-update.md.
 *
 * Web → native:
 *   "status"  {}  answered with { platform: "android", version, build }
 *   "update"  {}  Play's in-app update (immediate) if Play offers one, else the app's Play page
 *   "alert"   { title, message, update, later, required }  a native dialog,
 *             answered with { action: "update" | "later" | "postponed" }
 *
 * The version is the package's versionName, the build its versionCode.
 * The dialog's Update runs the update above; Later holds the dialog off
 * until the app's process next starts ("postponed" answers the pages
 * asking meanwhile). A required dialog has no Later, can't be dismissed,
 * and asks on every page.
 */
class AppUpdateComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "status" -> bridgeDelegate.destination.fragment.context?.let {
                replyWith(message.replacing(jsonData = AppVersion.status(it).toJson()))
            }
            "update" -> bridgeDelegate.destination.fragment.activity?.let(::update)
            "alert" -> {
                val alert = AppVersion.Alert.decode(message.jsonData) ?: return
                val activity = bridgeDelegate.destination.fragment.activity
                if (activity == null || !AppVersion.Asking.shouldAsk(alert.required)) answer(message, "postponed")
                else ask(activity, alert, message)
            }
            else -> Log.w(TAG, "Unknown app-update event: ${message.event}")
        }
    }

    private fun ask(activity: Activity, alert: AppVersion.Alert, message: Message) {
        AppVersion.Asking.showing = true
        val builder = MaterialAlertDialogBuilder(activity)
            .setTitle(alert.title)
            .setPositiveButton(alert.update) { _, _ ->
                AppVersion.Asking.showing = false
                update(activity)
                answer(message, "update")
            }
            .setCancelable(!alert.required)
        if (alert.message.isNotBlank()) builder.setMessage(alert.message)
        if (!alert.required) {
            builder.setNegativeButton(alert.later) { dialog, _ -> dialog.cancel() }
            builder.setOnCancelListener {
                AppVersion.Asking.showing = false
                AppVersion.Asking.postponed = true
                answer(message, "later")
            }
        }
        builder.show()
    }

    private fun answer(message: Message, action: String) {
        replyWith(message.replacing(jsonData = AppVersion.AlertReply(action).toJson()))
    }

    private fun update(activity: Activity) {
        val component = activity as? androidx.activity.ComponentActivity ?: return openStore(activity)
        val manager = AppUpdateManagerFactory.create(activity)
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                val immediate = AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build()
                if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE || !info.isUpdateTypeAllowed(immediate)) {
                    return@addOnSuccessListener openStore(activity)
                }
                val launcher = registerLauncher(component)
                manager.startUpdateFlowForResult(info, launcher, immediate)
            }
            .addOnFailureListener { openStore(activity) }
    }

    private fun registerLauncher(activity: androidx.activity.ComponentActivity): androidx.activity.result.ActivityResultLauncher<IntentSenderRequest> {
        var launcher: androidx.activity.result.ActivityResultLauncher<IntentSenderRequest>? = null
        launcher = activity.activityResultRegistry.register("bridgekit-app-update-${java.util.UUID.randomUUID()}",
                                                            ActivityResultContracts.StartIntentSenderForResult()) { launcher?.unregister() }
        return launcher
    }

    private fun openStore(activity: Activity) {
        val id = activity.packageName
        try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$id")))
        } catch (error: ActivityNotFoundException) {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$id")))
        }
    }
}

internal object AppVersion {
    @Serializable
    data class Status(val platform: String = "android", val version: String, val build: String) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { encodeDefaults = true; ignoreUnknownKeys = true }

    @Serializable
    data class Alert(val title: String = "", val message: String = "", val update: String = "",
                     val later: String = "", val required: Boolean = false) {
        companion object {
            /** The message's alert; null without a title and an Update button (and a Later one, unless required). */
            fun decode(data: String): Alert? = runCatching { json.decodeFromString(serializer(), data) }.getOrNull()
                ?.takeIf { it.title.isNotBlank() && it.update.isNotBlank() && (it.required || it.later.isNotBlank()) }
        }
    }

    @Serializable
    data class AlertReply(val action: String) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    /** Whether to ask now: not over a dialog already up, nor after Later unless required. */
    object Asking {
        var showing = false
        var postponed = false

        fun shouldAsk(required: Boolean): Boolean = !showing && (required || !postponed)
    }

    fun status(context: Context): Status {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
        return Status(version = info.versionName.orEmpty(), build = code.toString())
    }
}
