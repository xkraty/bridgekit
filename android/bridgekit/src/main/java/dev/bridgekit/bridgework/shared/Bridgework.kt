// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti)
// at 444ca73. See THIRD_PARTY_NOTICES.md.

package dev.bridgekit.bridgework.shared

import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import dev.bridgekit.bridgework.alert.AlertComponent
import dev.bridgekit.bridgework.button.ButtonComponent
import dev.bridgekit.bridgework.form.FormComponent
import dev.bridgekit.bridgework.reviewprompt.ReviewPromptComponent
import dev.bridgekit.bridgework.share.ShareComponent
import dev.bridgekit.bridgework.theme.ThemeComponent
import dev.hotwire.core.bridge.BridgeComponentFactory
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.launch

object Bridgework {
    val coreComponents = listOf(
        BridgeComponentFactory("alert", ::AlertComponent),
        BridgeComponentFactory("button", ::ButtonComponent),
        BridgeComponentFactory("form", ::FormComponent),
        BridgeComponentFactory("review-prompt", ::ReviewPromptComponent),
        BridgeComponentFactory("share", ::ShareComponent),
        BridgeComponentFactory("theme", ::ThemeComponent),
    ).toTypedArray()

    // Observe an event with a strongly typed payload:
    // Bridgework.observe(this, Events.themeDidChange) { uiMode: Int ->
    //     Log.d("THEME", uiMode.toString())
    // }
    inline fun <reified T : Any> observe(
        owner: LifecycleOwner,
        event: BridgeNotification<T>,
        crossinline handler: (T) -> Unit
    ): Job = owner.lifecycleScope.launch {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            bus
                .filter { (name, _) -> name == event.name }
                .mapNotNull { (_, p) -> p as? T }
                .collect { handler(it) }
        }
    }

    // Post an event with a strongly typed payload:
    // Bridgework.post(Events.didReceiveNotificationToken, deviceToken)
    fun <T : Any> post(event: BridgeNotification<T>, payload: T) {
        bus.tryEmit(event.name to payload)
    }

    data class BridgeNotification<T : Any>(val name: String)
    val bus = MutableSharedFlow<Pair<String, Any>>(extraBufferCapacity = 64)
}
