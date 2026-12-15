package dev.bridgekit.stripe

import android.app.Activity
import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import java.util.UUID

/**
 * Opens one of the host activities (StripePaymentActivity,
 * StripeOnboardingActivity) for a reply.
 *
 * It registers on the activity's registry: components are created after the
 * fragment started, when the lifecycle-bound registerForActivityResult
 * refuses. A registration made that way doesn't survive its activity, so
 * the launch also settles when the activity is destroyed, with "failed".
 * The server stays the judge of what happened (a webhook for a payment,
 * the account's state for an onboarding).
 */
internal object StripeHost {
    const val EXTRA_REQUEST = "dev.bridgekit.stripe.REQUEST"
    const val EXTRA_SESSION = "dev.bridgekit.stripe.SESSION"
    const val EXTRA_STATUS = "dev.bridgekit.stripe.STATUS"
    const val EXTRA_ERROR = "dev.bridgekit.stripe.ERROR"

    fun launch(activity: ComponentActivity, intent: Intent, key: String, done: (StripeReply) -> Unit) {
        var settled = false
        var launcher: ActivityResultLauncher<Intent>? = null
        val watcher = object : DefaultLifecycleObserver {
            var onGone: () -> Unit = {}
            override fun onDestroy(owner: LifecycleOwner) = onGone()
        }
        fun settle(reply: StripeReply) {
            if (settled) return
            settled = true
            launcher?.unregister()
            activity.lifecycle.removeObserver(watcher)
            done(reply)
        }
        watcher.onGone = { settle(StripeReply("failed", "the app's screen was recreated")) }

        // A fresh key each time: a result parked for an old key would be
        // handed to a new registration at once.
        val registered = activity.activityResultRegistry.register(
            "$key-${UUID.randomUUID()}",
            ActivityResultContracts.StartActivityForResult()
        ) { result -> settle(reply(result.data)) }
        launcher = registered
        activity.lifecycle.addObserver(watcher)
        if (!settled) registered.launch(intent)
    }

    /** The reply a host activity finished with; none means it was closed some other way. */
    fun reply(data: Intent?): StripeReply {
        val status = data?.getStringExtra(EXTRA_STATUS) ?: return StripeReply("failed", "closed without an answer")
        return StripeReply(status, data.getStringExtra(EXTRA_ERROR))
    }

    /** Ends a host activity with [reply]. */
    fun finish(activity: Activity, reply: StripeReply) {
        activity.setResult(
            Activity.RESULT_OK,
            Intent().putExtra(EXTRA_STATUS, reply.status).putExtra(EXTRA_ERROR, reply.error)
        )
        activity.finish()
        // No exit animation: Stripe's own screen already animated away.
        @Suppress("DEPRECATION")
        activity.overridePendingTransition(0, 0)
    }
}
