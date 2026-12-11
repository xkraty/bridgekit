package dev.bridgekit

import android.os.Handler
import android.os.Looper

/**
 * A named event and the type of value it carries: bridgekit's channel
 * between the app's own native code and its components, outside any page.
 * Contract: docs/events.md.
 *
 * ```
 * Bridgekit.post(BridgekitEvent.DeviceToken, token)                 // app → bridgekit
 * val watching = Bridgekit.observe(BridgekitEvent.LockEnabled) { on ->  // bridgekit → app
 *     analytics.track("lock", on)
 * }
 * ```
 */
class BridgekitEvent<T>(val name: String) {
    override fun equals(other: Any?) = other is BridgekitEvent<*> && other.name == name
    override fun hashCode() = name.hashCode()
    override fun toString() = "BridgekitEvent($name)"

    companion object {
        /** App → push: a new FCM token, from FirebaseMessagingService.onNewToken. */
        @JvmField val DeviceToken = BridgekitEvent<String>("push.deviceToken")

        /** Push → app: the token as the page gets it, each time there is one. */
        @JvmField val PushToken = BridgekitEvent<String>("push.token")

        /** Theme → app: the night mode "theme" set (AppCompatDelegate.MODE_NIGHT_*). */
        @JvmField val ThemeChanged = BridgekitEvent<Int>("theme.changed")

        /** Lock → app: the lock was turned on (true, after the fingerprint) or off. */
        @JvmField val LockEnabled = BridgekitEvent<Boolean>("lock.enabled")
    }
}

/** Stops an observer; keep it as long as the observer should run. */
class BridgekitObservation internal constructor(private var stop: (() -> Unit)?) {
    fun cancel() {
        stop?.invoke()
        stop = null
    }
}

/**
 * The channel itself: `Bridgekit.events`. Handlers run on the main thread,
 * whichever thread posted (FirebaseMessagingService calls onNewToken on a
 * background one). The last value of each event is kept: `replay = true`
 * runs the handler at once with it.
 */
class BridgekitEvents internal constructor(
    /** Runs a delivery on the main thread; replaced in tests. */
    internal val onMain: (() -> Unit) -> Unit = ::runOnMain
) {
    private val observers = mutableMapOf<String, MutableMap<Any, (Any?) -> Unit>>()
    private val last = mutableMapOf<String, Any?>()

    fun <T> post(event: BridgekitEvent<T>, value: T) {
        onMain {
            last[event.name] = value
            observers[event.name]?.values?.toList()?.forEach { it(value) }
        }
    }

    @Suppress("UNCHECKED_CAST")
    fun <T> observe(event: BridgekitEvent<T>, replay: Boolean = false, handler: (T) -> Unit): BridgekitObservation {
        val key = Any()
        observers.getOrPut(event.name) { mutableMapOf() }[key] = { handler(it as T) }
        if (replay && last.containsKey(event.name)) handler(last[event.name] as T)
        return BridgekitObservation { observers[event.name]?.remove(key) }
    }

    @Suppress("UNCHECKED_CAST")
    fun <T> last(event: BridgekitEvent<T>): T? = last[event.name] as T?

    private companion object {
        fun runOnMain(block: () -> Unit) {
            val main = Looper.getMainLooper()
            if (main == null || Looper.myLooper() == main) block() else Handler(main).post(block)
        }
    }
}
