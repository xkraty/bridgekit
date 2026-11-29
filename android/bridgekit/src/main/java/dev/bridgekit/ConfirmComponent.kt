package dev.bridgekit

import android.content.DialogInterface
import android.util.Log
import androidx.appcompat.app.AlertDialog
import com.google.android.material.color.MaterialColors
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "confirm": every data-turbo-confirm on the page asks
 * with a native dialog. The web half is bridgekit/confirm.js, which takes
 * over Turbo's confirm hook; contract in docs/components/confirm.md.
 *
 * Web → native:
 *   "show"  { title, description?, confirm?, cancel?, destructive }
 * Native → web, as the reply to that "show" message:
 *   { confirmed }  true for the confirm button, false for cancel, back or a tap outside
 *
 * A Material dialog (the app theme must be a Material Components or
 * Material 3 one); a destructive confirm's button takes the theme's
 * colorError. Labels the page didn't set are the platform's own OK and
 * Cancel. Every "show" gets one answer, so Turbo's promise doesn't hang: an
 * unreadable message, a second confirm while one is up, or the screen
 * stopping with the dialog open is a no.
 */
class ConfirmComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var dialog: AlertDialog? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "show" -> ConfirmRequest.decode(message.jsonData)?.let { show(it, message) } ?: answer(message, confirmed = false)
            else -> Log.w(TAG, "Unknown confirm event: ${message.event}")
        }
    }

    private fun show(request: ConfirmRequest, message: Message) {
        val context = bridgeDelegate.destination.fragment.context
        if (context == null || dialog?.isShowing == true) {
            answer(message, confirmed = false)
            return
        }

        var answered = false
        val answerOnce = { confirmed: Boolean ->
            if (!answered) {
                answered = true
                answer(message, confirmed)
            }
        }

        dialog = MaterialAlertDialogBuilder(context)
            .setTitle(request.title)
            .setMessage(request.description)
            .setPositiveButton(request.confirm ?: context.getString(android.R.string.ok)) { _, _ -> answerOnce(true) }
            .setNegativeButton(request.cancel ?: context.getString(android.R.string.cancel)) { _, _ -> answerOnce(false) }
            .setOnDismissListener {
                answerOnce(false)
                dialog = null
            }
            .show()
            .also { shown ->
                if (request.destructive) {
                    shown.getButton(DialogInterface.BUTTON_POSITIVE)?.let { button ->
                        button.setTextColor(MaterialColors.getColor(button, androidx.appcompat.R.attr.colorError))
                    }
                }
            }
    }

    /**
     * The screen went away (another screen, the app backgrounded, the
     * activity recreated) with the dialog up: close it, which answers no
     * through the dismiss listener, rather than leak its window.
     */
    override fun onStop() {
        dialog?.dismiss()
    }

    /** Replies to this very message, not the latest "show". */
    private fun answer(message: Message, confirmed: Boolean) {
        replyWith(message.replacing(jsonData = ConfirmRequest.answer(confirmed)))
    }
}

@Serializable
internal data class ConfirmRequest(
    val title: String,
    val description: String? = null,
    val confirm: String? = null,
    val cancel: String? = null,
    val destructive: Boolean = false
) {
    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(jsonData: String): ConfirmRequest? = try {
            json.decodeFromString(serializer(), jsonData)
        } catch (error: IllegalArgumentException) {
            Log.w(TAG, "Unreadable confirm message: $jsonData", error)
            null
        }

        fun answer(confirmed: Boolean): String = """{"confirmed":$confirmed}"""
    }
}
