package dev.bridgekit.stripe

import android.util.Log
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The messages of "stripe-payment" and "stripe-onboarding", parsed with
 * kotlinx.serialization whatever Hotwire.config.jsonConverter the app
 * configured. See docs/components/stripe-payment.md and stripe-onboarding.md.
 */
internal object StripeMessages {
    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true; explicitNulls = false }

    fun <T> decode(serializer: KSerializer<T>, jsonData: String?, what: String): T? = try {
        jsonData?.let { json.decodeFromString(serializer, it) }
    } catch (error: IllegalArgumentException) {
        Log.w(TAG, "Unreadable $what message: $jsonData", error)
        null
    }

    fun <T> encode(serializer: KSerializer<T>, value: T): String = json.encodeToString(serializer, value)

    fun payment(jsonData: String?) = decode(PaymentRequest.serializer(), jsonData, "stripe-payment")
    fun onboarding(jsonData: String?) = decode(OnboardingRequest.serializer(), jsonData, "stripe-onboarding")
}

/** Both components' replies: a status, and an error for "failed" or "unavailable". */
@Serializable
internal data class StripeReply(val status: String, val error: String? = null) {
    fun toJson(): String = StripeMessages.encode(serializer(), this)
}

/** The appearance both read: colours as "#RRGGBB" or a colour resource's name, a radius in dp. */
@Serializable
internal data class StripeAppearance(
    val primary: String? = null,
    val background: String? = null,
    val text: String? = null,
    val secondaryText: String? = null,
    val danger: String? = null,
    val border: String? = null,
    val cornerRadius: Float? = null
)

/** stripe-payment's "pay". */
@Serializable
internal data class PaymentRequest(
    val publishableKey: String,
    val stripeAccount: String? = null,
    val paymentIntent: String? = null,
    val setupIntent: String? = null,
    val customer: Customer? = null,
    val merchantName: String? = null,
    val buttonLabel: String? = null,
    val style: String? = null,
    val delayedPaymentMethods: Boolean? = null,
    val billing: Billing? = null,
    val googlePay: GooglePay? = null,
    val appearance: StripeAppearance? = null
) {
    @Serializable
    data class Customer(val id: String, val ephemeralKey: String? = null, val session: String? = null)

    @Serializable
    data class GooglePay(val countryCode: String, val currencyCode: String? = null, val test: Boolean = false)

    @Serializable
    data class Billing(val name: String? = null, val email: String? = null, val phone: String? = null, val address: Address? = null)

    @Serializable
    data class Address(
        val line1: String? = null,
        val line2: String? = null,
        val city: String? = null,
        val state: String? = null,
        val postalCode: String? = null,
        val country: String? = null
    )
}

/** stripe-onboarding's "present". */
@Serializable
internal data class OnboardingRequest(
    val publishableKey: String,
    val clientSecret: String,
    val title: String? = null,
    val fullTermsOfServiceUrl: String? = null,
    val recipientTermsOfServiceUrl: String? = null,
    val privacyPolicyUrl: String? = null,
    val skipTermsOfServiceCollection: Boolean? = null,
    val collect: String? = null,
    val futureRequirements: String? = null,
    val requirements: Requirements? = null,
    val appearance: StripeAppearance? = null
) {
    @Serializable
    data class Requirements(val only: List<String>? = null, val exclude: List<String>? = null)
}

/** stripe-onboarding's "secret". */
@Serializable
internal data class OnboardingSecret(val clientSecret: String? = null)
