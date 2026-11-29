package dev.bridgekit

import android.util.Log
import com.google.android.play.core.review.ReviewManagerFactory
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "review": asks for Google Play's in-app review. The web
 * half is bridgekit--review (rendered by Bridgekit::Review); contract in
 * docs/components/review.md.
 *
 * Web → native:
 *   "request"  {}
 * No reply: Play doesn't say whether it showed anything.
 *
 * ReviewManager's requestReviewFlow, then launchReviewFlow. Asks at most
 * once per app launch (the process), however many pages ask; Play keeps
 * its own quota on top and shows nothing in a build not installed from
 * Play.
 */
class ReviewComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "request" -> request()
            else -> Log.w(TAG, "Unknown review event: ${message.event}")
        }
    }

    private fun request() {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        if (!ReviewGate.take()) return
        val manager = ReviewManagerFactory.create(activity)
        manager.requestReviewFlow().addOnCompleteListener { task ->
            if (task.isSuccessful && !activity.isFinishing) {
                manager.launchReviewFlow(activity, task.result)
            } else {
                Log.i(TAG, "No in-app review this time", task.exception)
            }
        }
    }
}

/** Once per process. */
internal object ReviewGate {
    @Volatile
    private var taken = false

    @Synchronized
    fun take(): Boolean {
        if (taken) return false
        taken = true
        return true
    }

    /** For tests. */
    @Synchronized
    fun reset() {
        taken = false
    }
}
