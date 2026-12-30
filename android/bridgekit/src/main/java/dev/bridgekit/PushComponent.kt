package dev.bridgekit

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "push": asks for permission to post notifications and
 * hands the page this install's FCM token, which the page POSTs to the
 * server with its own session. The web half is bridgekit--push (rendered by
 * Bridgekit::Push); contract in docs/components/push.md.
 *
 * Web → native, each answered with a reply:
 *   "register"  {}  asks for POST_NOTIFICATIONS if never asked, then gets the token
 *   "status"    {}  never prompts; gets the token only if already allowed
 * Native → web, the reply:
 *   { authorization: "granted" | "denied" | "undetermined", platform: "google", device, token? }
 *
 * The token comes from FirebaseMessaging, which the app brings with its own
 * Firebase setup (bridgekit only compiles against it): without it on the
 * classpath, or without a Firebase configuration, the reply has no token.
 * The app's FirebaseMessagingService passes rotated tokens on with
 * Bridgekit.post(BridgekitEvent.DeviceToken, token); each token is posted
 * back as BridgekitEvent.PushToken.
 *
 * Going through the page means no endpoint and no cookies here: Android's
 * WebView keeps its cookies apart from every HTTP client, and the page's
 * fetch already has them.
 */
class PushComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "register", "status" -> {
                val activity = bridgeDelegate.destination.fragment.activity ?: return
                Push.register(activity, asking = message.event == "register") { reply ->
                    replyWith(message.replacing(jsonData = reply.toJson()))
                }
            }
            "badge" -> PushBadge.decode(message.jsonData)?.let { badge ->
                // Android launchers count the app's notifications; there is
                // no number to set. 0 clears them, so the dot goes too.
                val context = bridgeDelegate.destination.fragment.context ?: return
                if (badge.count <= 0) NotificationManagerCompat.from(context).cancelAll()
            }
            else -> Log.w(TAG, "Unknown push event: ${message.event}")
        }
    }
}

/** Push registration for the app: the permission and the FCM token. */
internal object Push {
    @Serializable
    data class Reply(
        val authorization: String,
        val platform: String = "google",
        val device: String,
        val token: String? = null
    ) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { encodeDefaults = true; explicitNulls = false }
    private const val PREFS = "dev.bridgekit.push"
    private const val ASKED = "asked"

    /** The last token this process got. */
    var token: String? = null
        private set

    /** Gets the token from FCM; replaced in tests. */
    var fetchToken: ((String?) -> Unit) -> Unit = { done -> FirebaseTokens.fetch(done) }

    private var asking = false
    private val waiting = mutableListOf<() -> Unit>()

    init {
        Bridgekit.observe(BridgekitEvent.DeviceToken, replay = true) { received(it) }
    }

    private fun received(token: String) {
        if (token.isBlank() || token == this.token) return
        this.token = token
        Bridgekit.post(BridgekitEvent.PushToken, token)
    }

    fun register(activity: ComponentActivity, asking: Boolean, done: (Reply) -> Unit) {
        val authorization = authorization(activity)
        // Not from an activity on its way out (an app that restarts itself after
        // sign-in): Android drops the prompt unseen. The next page asks.
        if (asking && authorization == UNDETERMINED && !activity.isFinishing) return ask(activity) { finish(activity, done) }
        finish(activity, done)
    }

    private fun finish(context: Context, done: (Reply) -> Unit) {
        val authorization = authorization(context)
        if (authorization != GRANTED) return done(Reply(authorization, device = deviceName()))
        fetchToken { fetched ->
            fetched?.let(::received)
            done(Reply(GRANTED, device = deviceName(), token = fetched ?: token))
        }
    }

    /** POST_NOTIFICATIONS's prompt (Android 13+); messages arriving while it is up wait for it. */
    private fun ask(activity: ComponentActivity, then: () -> Unit) {
        waiting += then
        if (asking) return
        asking = true
        // A null answer: the activity went away with the prompt up; finish()
        // reads the permission as it stands, and the next page asks again.
        PermissionPrompt.launch(activity, Manifest.permission.POST_NOTIFICATIONS, "bridgekit-push") { answer ->
            if (answer != null) activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(ASKED, true).apply()
            asking = false
            val callbacks = waiting.toList()
            waiting.clear()
            callbacks.forEach { it() }
        }
    }

    /** "granted", "denied" or "undetermined" (Android 13+, never asked). */
    fun authorization(context: Context): String {
        val enabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
        if (Build.VERSION.SDK_INT < 33) return if (enabled) GRANTED else DENIED
        val permitted = ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val asked = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ASKED, false)
        return authorization(sdk = Build.VERSION.SDK_INT, enabled = enabled, permitted = permitted, asked = asked)
    }

    internal fun authorization(sdk: Int, enabled: Boolean, permitted: Boolean, asked: Boolean): String = when {
        sdk < 33 -> if (enabled) GRANTED else DENIED
        permitted && enabled -> GRANTED
        permitted -> DENIED // allowed, then the app's notifications turned off in Settings
        asked -> DENIED
        else -> UNDETERMINED
    }

    /** "Google Pixel 9", or the model alone when it already names its maker. */
    internal fun deviceName(manufacturer: String = Build.MANUFACTURER ?: "", model: String = Build.MODEL ?: ""): String {
        val maker = manufacturer.replaceFirstChar { it.uppercase() }
        return if (maker.isEmpty() || model.startsWith(maker, ignoreCase = true)) model else "$maker $model"
    }

    const val GRANTED = "granted"
    const val DENIED = "denied"
    const val UNDETERMINED = "undetermined"
}

/**
 * FCM, apart so that nothing touches its classes unless the app has it:
 * bridgekit compiles against firebase-messaging but doesn't ship it.
 */
internal object FirebaseTokens {
    fun fetch(done: (String?) -> Unit) {
        val available = try {
            Class.forName("com.google.firebase.messaging.FirebaseMessaging")
            true
        } catch (error: ClassNotFoundException) {
            false
        }
        if (!available) {
            Log.w(TAG, "push: add com.google.firebase:firebase-messaging to the app for a token")
            return done(null)
        }
        try {
            com.google.firebase.messaging.FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                if (!task.isSuccessful) Log.w(TAG, "push: no FCM token", task.exception)
                done(if (task.isSuccessful) task.result else null)
            }
        } catch (error: IllegalStateException) {
            // No google-services.json: Firebase was never initialised.
            Log.w(TAG, "push: Firebase isn't set up", error)
            done(null)
        }
    }
}

/** push's "badge". */
@Serializable
internal data class PushBadge(val count: Int) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "push badge")
    }
}
