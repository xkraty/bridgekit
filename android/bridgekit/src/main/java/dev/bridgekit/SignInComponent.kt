package dev.bridgekit

import android.content.Context
import android.os.CancellationSignal
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The native half of "sign-in": Sign in with Google through Android's
 * Credential Manager, handing the page Google's id token for the server to
 * verify. The web half is bridgekit--sign-in (rendered by
 * Bridgekit::SignIn); contract in docs/components/sign-in.md.
 *
 * Web → native:
 *   "sign-in"  { provider: "apple" | "google", nonce? }
 * Native → web, the reply:
 *   { status: "signed-in" | "cancelled" | "failed" | "unavailable",
 *     provider?, idToken?, nonce?, email?, givenName?, familyName?, error? }
 *
 * Google: the app's *web* OAuth client id (Google issues Android tokens to
 * it) in [googleServerClientId] or the string resource
 * bridgekit_google_client_id; the token's audience is that id. Apple has
 * no native sign-in on Android: "unavailable" (the web half hides Apple's
 * button there).
 */
class SignInComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var signingIn = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "sign-in" -> Messages.decode(SignInRequest.serializer(), message.jsonData, "sign-in")?.let { signIn(it, message) }
            else -> Log.w(TAG, "Unknown sign-in event: ${message.event}")
        }
    }

    private fun signIn(request: SignInRequest, message: Message) {
        fun answer(reply: SignIn.Reply) {
            signingIn = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        if (signingIn) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        if (request.provider != "google") return answer(SignIn.Reply("unavailable", request.provider, error = "no native sign-in for ${request.provider}"))
        val clientId = SignIn.clientId(activity)
            ?: return answer(SignIn.Reply("unavailable", "google", error = "no Google client id")).also {
                Log.e(TAG, "sign-in: set SignInComponent.googleServerClientId or the string bridgekit_google_client_id")
            }

        signingIn = true
        val option = GetSignInWithGoogleOption.Builder(clientId).apply { request.nonce?.let(::setNonce) }.build()
        val credentials = GetCredentialRequest.Builder().addCredentialOption(option).build()
        CredentialManager.create(activity).getCredentialAsync(
            activity, credentials, CancellationSignal(), ContextCompat.getMainExecutor(activity),
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(result: GetCredentialResponse) {
                    val credential = result.credential
                    if (credential !is CustomCredential || credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                        return answer(SignIn.Reply("failed", "google", error = "unexpected credential"))
                    }
                    val google = try {
                        GoogleIdTokenCredential.createFrom(credential.data)
                    } catch (error: RuntimeException) {
                        return answer(SignIn.Reply("failed", "google", error = "unreadable credential"))
                    }
                    answer(SignIn.reply(google.idToken, google.id, google.givenName, google.familyName, request.nonce))
                }

                override fun onError(e: GetCredentialException) {
                    Log.w(TAG, "sign-in: ${e.type}", e)
                    answer(SignIn.error(e))
                }
            }
        )
    }

    companion object {
        /** The app's web OAuth client id; null: the string bridgekit_google_client_id. */
        @JvmStatic var googleServerClientId: String? = null
    }
}

@Serializable
internal data class SignInRequest(val provider: String, val nonce: String? = null)

internal object SignIn {
    @Serializable
    data class Reply(
        val status: String,
        val provider: String? = null,
        val idToken: String? = null,
        val nonce: String? = null,
        val email: String? = null,
        val givenName: String? = null,
        val familyName: String? = null,
        val error: String? = null
    ) {
        fun toJson(): String = json.encodeToString(serializer(), this)
    }

    private val json = Json { explicitNulls = false }

    fun clientId(context: Context): String? {
        SignInComponent.googleServerClientId?.takeIf { it.isNotBlank() }?.let { return it }
        val id = context.resources.getIdentifier("bridgekit_google_client_id", "string", context.packageName)
        return if (id == 0) null else context.getString(id).takeIf { it.isNotBlank() }
    }

    fun reply(idToken: String?, email: String?, givenName: String?, familyName: String?, nonce: String?): Reply {
        if (idToken.isNullOrEmpty()) return Reply("failed", "google", error = "no id token")
        return Reply("signed-in", "google", idToken, nonce, email.nonEmpty(), givenName.nonEmpty(), familyName.nonEmpty())
    }

    fun error(error: GetCredentialException): Reply = when (error) {
        is GetCredentialCancellationException -> Reply("cancelled", "google")
        // No Google account on the phone, or none for this app's client.
        is NoCredentialException -> Reply("unavailable", "google", error = error.message)
        else -> Reply("failed", "google", error = error.message ?: error.type)
    }

    private fun String?.nonEmpty(): String? = this?.trim()?.takeIf { it.isNotEmpty() }
}
