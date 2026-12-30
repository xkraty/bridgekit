package dev.bridgekit

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import java.util.UUID

/**
 * A runtime permission prompt for the components that ask (push, contacts).
 *
 * It registers on the activity's registry: components are created after the
 * fragment started, when the lifecycle-bound registerForActivityResult
 * refuses. A registration made that way doesn't survive the activity: if it
 * is recreated while the prompt is up (a rotation, or the theme component
 * changing the night mode), the answer goes to the new activity and nobody
 * hears it. So the prompt also settles when its activity is destroyed, with
 * null for "no answer", and the caller reads the permission as it stands.
 *
 * Each prompt answered is remembered as asked ([Permissions.noteAsked]), so the
 * permissions component can tell "never asked" from "don't ask again".
 */
internal object PermissionPrompt {
    /** Asks for [permission]; [done] runs once, with the answer or null. */
    fun launch(activity: ComponentActivity, permission: String, key: String, done: (Boolean?) -> Unit) {
        var settled = false
        var launcher: ActivityResultLauncher<String>? = null
        val watcher = object : DefaultLifecycleObserver {
            var onGone: () -> Unit = {}
            override fun onDestroy(owner: LifecycleOwner) = onGone()
        }
        fun settle(granted: Boolean?) {
            if (settled) return
            settled = true
            if (granted != null) Permissions.noteAsked(activity, permission)
            launcher?.unregister()
            activity.lifecycle.removeObserver(watcher)
            done(granted)
        }
        watcher.onGone = { settle(null) }

        // A fresh key each time: a result parked for an old key would be
        // handed to a new registration at once.
        val registered = activity.activityResultRegistry.register(
            "$key-${UUID.randomUUID()}",
            ActivityResultContracts.RequestPermission()
        ) { settle(it) }
        launcher = registered
        activity.lifecycle.addObserver(watcher)
        if (!settled) registered.launch(permission)
    }
}

/** Where [Permissions.noteAsked] remembers the prompts shown, one boolean per permission. */
internal fun Context.permissionPreferences() =
    applicationContext.getSharedPreferences("dev.bridgekit.permissions", Context.MODE_PRIVATE)
