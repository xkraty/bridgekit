package dev.bridgekit

import android.app.Activity
import android.app.Application
import android.app.Dialog
import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import androidx.core.graphics.drawable.toDrawable
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.widget.TextViewCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleInitializer
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.startup.AppInitializer
import com.google.android.material.button.MaterialButton
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.lang.ref.WeakReference
import java.util.WeakHashMap
import kotlinx.serialization.Serializable
import kotlin.math.roundToLong

/**
 * The native half of "lock": locks the app behind a fingerprint, face unlock
 * or the device's PIN, on launch and after a while in the background. The
 * web half is bridgekit--lock (rendered by Bridgekit::Lock); contract in
 * docs/components/lock.md.
 *
 * Web → native, each answered with a reply:
 *   "connect"  { title?, button?, after? }  while on, refreshes the stored strings
 *   "enable"   { title, button, after }     asks for the fingerprint (or PIN) first
 *   "disable"  {}
 * Native → web, the reply to each:
 *   { available, kind, enabled, after }
 *
 * The component only flips the setting. [AppLock] does the locking, and the
 * app installs it once, in Application.onCreate:
 *
 * ```
 * AppLock.install(this)
 * ```
 *
 * The setting lives in SharedPreferences, per install: it is the device's,
 * not the account's. The app turns it off on sign-out ([AppLock.disable], or
 * Bridgekit::Lock.disable_data on the sign-out button).
 */
class LockComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val request = LockRequest.decode(message.jsonData) ?: LockRequest()
        when (message.event) {
            "connect" -> {
                if (!AppLock.isInstalled) Log.w(TAG, "lock: AppLock.install wasn't called in Application.onCreate, so a cold start isn't locked")
                AppLock.install(activity.application)
                AppLock.refresh(activity, request)
                answer(message, activity)
            }
            "enable" -> {
                AppLock.install(activity.application)
                AppLock.enable(activity, request) { answer(message, activity) }
            }
            "disable" -> {
                AppLock.disable(activity)
                answer(message, activity)
            }
            else -> Log.w(TAG, "Unknown lock event: ${message.event}")
        }
    }

    private fun answer(message: Message, context: Context) {
        replyWith(message.replacing(jsonData = AppLock.status(context).toJson()))
    }
}

/**
 * The lock itself: the device's events, the lock screen and the system
 * prompt. One per process; the app installs it at launch.
 */
object AppLock {
    private const val PREFERENCES = "dev.bridgekit.lock"
    private const val SETTINGS = "settings"

    private val state = LockState()
    private var installed = false
    private var resumed: WeakReference<Activity>? = null

    /** The prompt that is up: its activity, and what to do if it never answers. */
    private class Pending(val activity: WeakReference<Activity>, val abandon: () -> Unit)
    private var pending: Pending? = null

    /** The lock screens, one window per covered activity. */
    private val covers = WeakHashMap<Activity, Dialog>()

    internal val isInstalled: Boolean get() = installed

    /**
     * Starts watching the app's activities; locks now if the lock is on.
     * Call once in Application.onCreate. Calling it again does nothing.
     */
    @JvmStatic
    fun install(application: Application) {
        if (installed) return
        installed = true
        state.launched(settings(application).enabled)
        application.registerActivityLifecycleCallbacks(activities)
        // ProcessLifecycleOwner starts from androidx.startup's provider, which
        // some apps remove (to set up WorkManager themselves): start it here.
        AppInitializer.getInstance(application).initializeComponent(ProcessLifecycleInitializer::class.java)
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStop(owner: LifecycleOwner) =
                state.left(settings(application).enabled, SystemClock.elapsedRealtime())

            override fun onStart(owner: LifecycleOwner) {
                val settings = settings(application)
                state.returned(settings.enabled, settings.afterMillis, SystemClock.elapsedRealtime())
            }
        })
    }

    /** Turns the lock off and takes the lock screen away: for sign-out. */
    @JvmStatic
    fun disable(context: Context) {
        val was = settings(context).enabled
        save(context, settings(context).copy(enabled = false))
        unlock()
        if (was) Bridgekit.post(BridgekitEvent.LockEnabled, false)
        resumed?.get()?.let(::applyRecents)
    }

    internal fun status(context: Context): LockStatus {
        val capability = systemCapability(context)
        val settings = settings(context)
        return LockStatus(capability.available, capability.kind, capability.available && settings.enabled, settings.after.toInt())
    }

    /** While the lock is on, the page's strings and delay replace the stored ones. */
    internal fun refresh(context: Context, request: LockRequest) {
        val settings = settings(context)
        if (settings.enabled) save(context, settings.merge(request))
    }

    /** Turns the lock on once the person proves they can unlock; false on a cancel. */
    internal fun enable(activity: Activity, request: LockRequest, done: (Boolean) -> Unit) {
        val host = activity as? FragmentActivity ?: return done(false)
        if (!systemCapability(activity).available || host.supportFragmentManager.isStateSaved) return done(false)
        if (!state.beginAuthentication()) return done(settings(activity).enabled)
        val next = settings(activity).merge(request)

        var answered = false
        val finish = { unlocked: Boolean ->
            if (!answered) {
                answered = true
                done(unlocked)
            }
        }
        pending = Pending(WeakReference(activity)) {
            state.abandonAuthentication()
            finish(false)
        }
        authenticate(host, next.title) { unlocked ->
            pending = null
            state.endAuthentication(unlocked = false)
            if (unlocked) {
                save(activity, next.copy(enabled = true))
                Bridgekit.post(BridgekitEvent.LockEnabled, true)
                resumed?.get()?.let(::applyRecents)
            }
            finish(unlocked)
        }
    }

    private val activities = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = applyRecents(activity)

        override fun onActivityResumed(activity: Activity) {
            resumed = WeakReference(activity)
            // Only a FragmentActivity can show BiometricPrompt. Another one (a
            // library's sign-in or billing screen) isn't covered: a lock
            // screen there could never unlock.
            val host = activity as? FragmentActivity ?: return
            when (state.activated()) {
                LockState.Screen.PAGE -> uncover(host)
                LockState.Screen.LOCK -> cover(host)
                LockState.Screen.LOCK_AND_PROMPT -> {
                    cover(host)
                    prompt(host)
                }
            }
        }

        override fun onActivityPaused(activity: Activity) {
            if (resumed?.get() === activity) resumed = null
        }

        override fun onActivityDestroyed(activity: Activity) {
            covers.remove(activity)?.dismiss()
            // A prompt whose activity is gone for good never answers. Across a
            // rotation it survives in BiometricPrompt's view model and answers.
            val prompt = pending
            if (prompt?.activity?.get() === activity && !activity.isChangingConfigurations) {
                pending = null
                prompt.abandon()
            }
        }

        override fun onActivityStarted(activity: Activity) = Unit
        override fun onActivityStopped(activity: Activity) = Unit
        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
    }

    /**
     * Asks for the fingerprint (or PIN). A device that no longer has a PIN
     * can't be checked, so it unlocks and the setting turns off.
     */
    private fun prompt(activity: FragmentActivity) {
        if (!state.locked) return
        if (!systemCapability(activity).available) return disable(activity)
        // BiometricPrompt refuses, without calling back, after onSaveInstanceState.
        if (activity.supportFragmentManager.isStateSaved) return
        if (!state.beginAuthentication()) return
        pending = Pending(WeakReference(activity)) { state.abandonAuthentication() }
        authenticate(activity, settings(activity).title) { unlocked ->
            pending = null
            state.endAuthentication(unlocked)
            if (unlocked) unlock()
        }
    }

    private fun unlock() {
        state.unlock()
        covers.values.toList().forEach(Dialog::dismiss)
        covers.clear()
    }

    /**
     * The lock screen: a full-screen window of its own, above the activity's
     * sheets and dialogs. It can't be cancelled, so Back, TalkBack and a
     * hardware keyboard stay on it too. BiometricPrompt opens above it.
     */
    private fun cover(activity: FragmentActivity) {
        if (covers[activity]?.isShowing == true || activity.isFinishing || activity.isDestroyed) return
        activity.window?.let { WindowCompat.getInsetsController(it, it.decorView).hide(WindowInsetsCompat.Type.ime()) }

        val settings = settings(activity)
        val dialog = Dialog(activity).apply {
            requestWindowFeature(Window.FEATURE_NO_TITLE)
            setCancelable(false)
            setContentView(LockScreen.build(activity, settings) { prompt(activity) })
        }
        dialog.window?.apply {
            setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            setBackgroundDrawable(LockScreen.background(activity).toDrawable())
            clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            setWindowAnimations(0)
            decorView.setPadding(0, 0, 0, 0)
        }
        dialog.show()
        covers[activity] = dialog
    }

    private fun uncover(activity: Activity) {
        covers.remove(activity)?.dismiss()
    }

    /** Android 13+: no recents screenshot while the lock is on. */
    private fun applyRecents(activity: Activity) {
        if (Build.VERSION.SDK_INT >= 33) activity.setRecentsScreenshotEnabled(!settings(activity).enabled)
    }

    private fun settings(context: Context): LockSettings =
        LockSettings.decode(preferences(context).getString(SETTINGS, null))

    private fun save(context: Context, settings: LockSettings) {
        preferences(context).edit { putString(SETTINGS, settings.toJson()) }
    }

    private fun preferences(context: Context) =
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** What the device offers: a PIN, pattern or password at least. */
    private fun systemCapability(context: Context): LockCapability {
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        if (keyguard?.isDeviceSecure != true) return LockCapability.UNAVAILABLE
        val enrolled = BiometricManager.from(context).canAuthenticate(BIOMETRIC_WEAK) == BiometricManager.BIOMETRIC_SUCCESS
        val packages = context.packageManager
        val face = Build.VERSION.SDK_INT >= 29 && packages.hasSystemFeature(PackageManager.FEATURE_FACE)
        return LockCapability(true, LockCapability.kind(enrolled, packages.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT), face))
    }

    /** A biometric, with the device's PIN, pattern or password as the fallback. */
    private fun authenticate(activity: FragmentActivity, title: String, done: (Boolean) -> Unit) {
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setAllowedAuthenticators(BIOMETRIC_WEAK or DEVICE_CREDENTIAL)
            .build()
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = done(true)

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                Log.i(TAG, "lock: not unlocked: $errString")
                done(false)
            }
        }).authenticate(info)
    }
}

/**
 * When the app locks and prompts, apart from Android so it can be tested on
 * the JVM. Times are SystemClock.elapsedRealtime() ms.
 */
internal class LockState {
    enum class Screen { PAGE, LOCK, LOCK_AND_PROMPT }

    var locked = false
        private set
    var authenticating = false
        private set

    /** The prompt opens by itself once per return; after a cancel it waits for the button. */
    private var promptOnReturn = false
    private var backgroundedAt: Long? = null

    fun launched(enabled: Boolean) {
        if (enabled) lock()
    }

    /** The app went to the background. The system prompt and the PIN screen don't count. */
    fun left(enabled: Boolean, now: Long) {
        if (!enabled || authenticating || backgroundedAt != null) return
        backgroundedAt = now
    }

    /**
     * The app is coming back: it locks if it was away long enough, and a
     * lock left from before (a cancel) prompts again.
     */
    fun returned(enabled: Boolean, afterMillis: Long, now: Long) {
        val since = backgroundedAt
        backgroundedAt = null
        if (authenticating || since == null) return
        if (locked) promptOnReturn = true
        else if (LockPolicy.shouldLock(enabled, since, now, afterMillis)) lock()
    }

    /** An activity is in front: what it shows. While a prompt is up, the lock screen stays. */
    fun activated(): Screen = when {
        !locked -> Screen.PAGE
        authenticating -> Screen.LOCK
        promptOnReturn -> {
            promptOnReturn = false
            Screen.LOCK_AND_PROMPT
        }
        else -> Screen.LOCK
    }

    /** False while another prompt is up. */
    fun beginAuthentication(): Boolean {
        if (authenticating) return false
        authenticating = true
        return true
    }

    fun endAuthentication(unlocked: Boolean) {
        authenticating = false
        if (unlocked) unlock()
    }

    /** The prompt's activity went away without an answer: the next one prompts again. */
    fun abandonAuthentication() {
        authenticating = false
        if (locked) promptOnReturn = true
    }

    fun unlock() {
        locked = false
        promptOnReturn = false
    }

    private fun lock() {
        locked = true
        promptOnReturn = true
    }
}

internal object LockPolicy {
    /** Away for `afterMillis` or more. A clock gone back counts as long enough. */
    fun shouldLock(enabled: Boolean, since: Long, now: Long, afterMillis: Long): Boolean {
        if (!enabled) return false
        val away = now - since
        return away < 0 || away >= afterMillis
    }
}

/** What "connect" and "enable" carry; anything missing keeps what's stored. */
@Serializable
internal data class LockRequest(
    val title: String? = null,
    val button: String? = null,
    val after: Double? = null
) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "lock")
    }
}

/** What's stored on the device. */
@Serializable
internal data class LockSettings(
    val enabled: Boolean = false,
    val title: String = "Unlock",
    val button: String = "Unlock",
    val after: Double = 60.0
) {
    val afterMillis: Long get() = (after * 1000).roundToLong()

    fun merge(request: LockRequest) = copy(
        title = request.title?.trim()?.takeIf { it.isNotEmpty() } ?: title,
        button = request.button?.trim()?.takeIf { it.isNotEmpty() } ?: button,
        after = request.after?.takeIf { it.isFinite() }?.let { Math.round(it).toDouble().coerceIn(0.0, 3600.0) } ?: after
    )

    fun toJson(): String = Messages.json.encodeToString(serializer(), this)

    companion object {
        fun decode(json: String?): LockSettings =
            json?.let { Messages.decode(serializer(), it, "stored lock") } ?: LockSettings()
    }
}

internal data class LockCapability(val available: Boolean, val kind: String) {
    companion object {
        val UNAVAILABLE = LockCapability(false, "none")

        /** Android can't say which biometric unlocks: the hardware is the hint. */
        fun kind(enrolled: Boolean, fingerprint: Boolean, face: Boolean): String = when {
            !enrolled -> "passcode"
            fingerprint && !face -> "fingerprint"
            face && !fingerprint -> "face"
            else -> "biometrics"
        }
    }
}

/** The reply to every message. */
@Serializable
internal data class LockStatus(
    val available: Boolean,
    val kind: String,
    val enabled: Boolean,
    val after: Int
) {
    fun toJson(): String = Messages.json.encodeToString(serializer(), this)
}

/** The screen while locked: a lock symbol, the title, and a button to ask again. */
internal object LockScreen {
    fun build(context: Context, settings: LockSettings, onUnlock: () -> Unit): View {
        val density = context.resources.displayMetrics.density
        val padding = (24 * density).toInt()

        val symbol = ImageView(context).apply {
            setImageResource(android.R.drawable.ic_lock_idle_lock)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            imageTintList = themeColors(context, android.R.attr.textColorSecondary)
        }
        val title = TextView(context).apply {
            text = settings.title
            gravity = Gravity.CENTER
            TextViewCompat.setTextAppearance(this, com.google.android.material.R.style.TextAppearance_Material3_TitleMedium)
            setPadding(0, padding, 0, padding)
        }
        val button = MaterialButton(context).apply {
            text = settings.button
            setOnClickListener { onUnlock() }
        }
        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(padding, padding, padding, padding)
            addView(symbol, LinearLayout.LayoutParams((56 * density).toInt(), (56 * density).toInt()))
            addView(title)
            addView(button)
        }

        return FrameLayout(context).apply {
            layoutParams = FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            setBackgroundColor(background(context))
            addView(column, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        }
    }

    /** The theme's window background colour. */
    fun background(context: Context): Int = themeColor(context, android.R.attr.colorBackground)

    private fun themeColor(context: Context, attribute: Int): Int {
        val value = TypedValue()
        context.theme.resolveAttribute(attribute, value, true)
        return if (value.resourceId != 0) ContextCompat.getColor(context, value.resourceId) else value.data
    }

    private fun themeColors(context: Context, attribute: Int): ColorStateList? {
        val value = TypedValue()
        if (!context.theme.resolveAttribute(attribute, value, true)) return null
        return if (value.resourceId != 0) ContextCompat.getColorStateList(context, value.resourceId) else ColorStateList.valueOf(value.data)
    }
}
