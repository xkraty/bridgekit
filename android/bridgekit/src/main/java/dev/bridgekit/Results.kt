package dev.bridgekit

import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContract
import java.util.UUID

/**
 * One activity result, registered on the activity's registry and dropped
 * once it arrives. The activity's registry, not the fragment's
 * registerForActivityResult: components are created after the fragment
 * started, when the lifecycle-bound one refuses to register. A fresh key
 * each time, so a result parked for an old key is never handed on stale.
 */
internal object Results {
    fun <I, O> launch(
        activity: ComponentActivity,
        name: String,
        contract: ActivityResultContract<I, O>,
        input: I,
        onResult: (O) -> Unit
    ): Boolean {
        var launcher: ActivityResultLauncher<I>? = null
        var done = false
        launcher = activity.activityResultRegistry.register("bridgekit-$name-${UUID.randomUUID()}", contract) { result ->
            done = true
            launcher?.unregister()
            onResult(result)
        }
        if (done) return true
        return try {
            launcher.launch(input)
            true
        } catch (error: RuntimeException) {
            // ActivityNotFoundException, or an intent the system refused.
            launcher.unregister()
            false
        }
    }
}
