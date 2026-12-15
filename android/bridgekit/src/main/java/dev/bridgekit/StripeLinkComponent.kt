package dev.bridgekit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "stripe-link": a Stripe-hosted page (an Account Link
 * for Connect onboarding) in a Custom Tab, back to the page when the person
 * returns. No Stripe SDK. The web half is bridgekit--stripe-link (rendered
 * by Bridgekit::StripeOnboarding with link: true); contract in
 * docs/components/stripe-onboarding.md.
 *
 * Web → native:
 *   "open"  { url, callbackScheme? }
 * Native → web, the reply:
 *   { status: "returned" | "failed", error? }
 *
 * "returned" comes when the app is back in front after the tab: the person
 * finished (Stripe sent them to the return URL, whose page redirects to
 * callbackScheme://…) or closed the tab. The page then reads the account's
 * state from the server. To close the tab on its own at the end, the app
 * routes its callback scheme to [StripeLinkReturnActivity] in its manifest.
 */
class StripeLinkComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var waiting: LifecycleEventObserver? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "open" -> Messages.decode(StripeLinkRequest.serializer(), message.jsonData, "stripe-link")?.let { open(it, message) }
            else -> Log.w(TAG, "Unknown stripe-link event: ${message.event}")
        }
    }

    private fun open(request: StripeLinkRequest, message: Message) {
        val activity = bridgeDelegate.destination.fragment.activity
        val uri = StripeLink.uri(request.url)
        if (activity == null || uri == null) return answer(message, "failed", "no page to open")
        if (waiting != null) return

        // Back in front after having left for the tab: the person is done.
        var left = false
        val observer = object : LifecycleEventObserver {
            override fun onStateChanged(source: LifecycleOwner, event: Lifecycle.Event) {
                when (event) {
                    Lifecycle.Event.ON_STOP -> left = true
                    Lifecycle.Event.ON_RESUME -> if (left) finish(source, this, message, "returned")
                    Lifecycle.Event.ON_DESTROY -> source.lifecycle.removeObserver(this).also { waiting = null }
                    else -> Unit
                }
            }
        }
        waiting = observer
        StripeLinkReturnActivity.opener = activity.javaClass
        try {
            activity.startActivity(StripeLink.customTab(uri))
            activity.lifecycle.addObserver(observer)
        } catch (error: ActivityNotFoundException) {
            waiting = null
            answer(message, "failed", "no browser")
        }
    }

    private fun finish(owner: LifecycleOwner, observer: LifecycleEventObserver, message: Message, status: String) {
        owner.lifecycle.removeObserver(observer)
        waiting = null
        answer(message, status)
    }

    private fun answer(message: Message, status: String, error: String? = null) {
        replyWith(message.replacing(jsonData = StripeLink.reply(status, error)))
    }
}

/**
 * Where the app's callback scheme lands when Stripe's page sends the person
 * back: brings the screen that opened the tab to the front, which closes
 * the tab above it. The app routes its scheme here in its manifest:
 *
 *     <activity android:name="dev.bridgekit.StripeLinkReturnActivity" android:exported="true">
 *       <intent-filter>
 *         <action android:name="android.intent.action.VIEW" />
 *         <category android:name="android.intent.category.DEFAULT" />
 *         <category android:name="android.intent.category.BROWSABLE" />
 *         <data android:scheme="myapp" android:host="stripe-link" />
 *       </intent-filter>
 *     </activity>
 */
class StripeLinkReturnActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val target = opener?.let { Intent(this, it) } ?: packageManager.getLaunchIntentForPackage(packageName)
        target?.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        target?.let(::startActivity)
        finish()
    }

    companion object {
        /** The activity that opened the tab, to return to. */
        @Volatile internal var opener: Class<out Activity>? = null
    }
}

@Serializable
internal data class StripeLinkRequest(val url: String, val callbackScheme: String? = null)

internal object StripeLink {
    /** Only web pages: anything else isn't Stripe's hosted page. */
    fun uri(url: String): Uri? = Uri.parse(url).takeIf { it.scheme == "https" || it.scheme == "http" }

    /**
     * A Custom Tab without androidx.browser: the session extra is what makes
     * Chrome (and other browsers that support it) open one; elsewhere it's
     * the browser.
     */
    fun customTab(uri: Uri): Intent = Intent(Intent.ACTION_VIEW, uri).apply {
        putExtras(Bundle().apply { putBinder("android.support.customtabs.extra.SESSION", null) })
        putExtra("android.support.customtabs.extra.SHARE_STATE", 2) // off
    }

    @Serializable
    data class Reply(val status: String, val error: String? = null)

    fun reply(status: String, error: String? = null): String = Messages.json.encodeToString(Reply.serializer(), Reply(status, error))
}
