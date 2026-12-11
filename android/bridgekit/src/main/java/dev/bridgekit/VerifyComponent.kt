package dev.bridgekit

import android.os.Build
import android.util.Log
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "verify": a fingerprint, the face or the screen lock
 * before one action of the page goes ahead. The web half is
 * bridgekit--verify (put on an element by Bridgekit::Verify.data);
 * contract in docs/components/verify.md.
 *
 * Web → native:
 *   "verify"  { reason }
 * Native → web, the reply:
 *   { status: "verified" | "cancelled" | "failed" | "unavailable" }
 *
 * BiometricPrompt with the device credential as the fallback (strong
 * biometrics from Android 11, weak before, as BiometricPrompt allows).
 * "unavailable" with no screen lock set.
 */
class VerifyComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var verifying = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "verify" -> verify(Messages.decode(VerifyRequest.serializer(), message.jsonData, "verify") ?: VerifyRequest(), message)
            else -> Log.w(TAG, "Unknown verify event: ${message.event}")
        }
    }

    private fun verify(request: VerifyRequest, message: Message) {
        fun answer(status: String) {
            verifying = false
            replyWith(message.replacing(jsonData = """{"status":"$status"}"""))
        }
        if (verifying) return
        val activity = bridgeDelegate.destination.fragment.activity as? FragmentActivity ?: return answer("unavailable")
        val authenticators = Verify.authenticators(Build.VERSION.SDK_INT)
        if (BiometricManager.from(activity).canAuthenticate(authenticators) != BiometricManager.BIOMETRIC_SUCCESS) return answer("unavailable")

        verifying = true
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(Verify.reason(request.reason, activity.getString(R.string.bridgekit_verify_reason)))
            .setAllowedAuthenticators(authenticators)
            .build()
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = answer("verified")
            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) = answer(Verify.status(errorCode))
            // A finger not recognised: the prompt stays up for another try.
            override fun onAuthenticationFailed() = Unit
        }).authenticate(info)
    }
}

@Serializable
internal data class VerifyRequest(val reason: String? = null)

internal object Verify {
    /** BIOMETRIC_STRONG with DEVICE_CREDENTIAL isn't allowed before Android 11. */
    fun authenticators(sdk: Int): Int = if (sdk >= 30) BIOMETRIC_STRONG or DEVICE_CREDENTIAL else BIOMETRIC_WEAK or DEVICE_CREDENTIAL

    fun reason(reason: String?, fallback: String): String = reason?.trim()?.takeIf { it.isNotEmpty() } ?: fallback

    fun status(errorCode: Int): String = when (errorCode) {
        BiometricPrompt.ERROR_USER_CANCELED, BiometricPrompt.ERROR_NEGATIVE_BUTTON, BiometricPrompt.ERROR_CANCELED -> "cancelled"
        BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL, BiometricPrompt.ERROR_HW_NOT_PRESENT,
        BiometricPrompt.ERROR_HW_UNAVAILABLE, BiometricPrompt.ERROR_NO_BIOMETRICS -> "unavailable"
        else -> "failed"
    }
}
