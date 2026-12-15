package dev.bridgekit.stripe

import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * bridgekit's Stripe components, in a module of their own so that only apps
 * that take payments bring Stripe's SDK. Registered next to the rest:
 *
 * ```
 * Hotwire.registerBridgeComponents(
 *     *(Bridgekit.components + BridgekitStripe.components).toTypedArray()
 * )
 * ```
 *
 * Both are server-driven: the page's endpoint answers with the client
 * secrets and every option (docs/components/stripe-payment.md,
 * docs/components/stripe-onboarding.md), so the app holds no Stripe keys and
 * needs no release to change them.
 */
object BridgekitStripe {
    /** "stripe-payment" and "stripe-onboarding". */
    val components: List<BridgeComponentFactory<HotwireDestination, BridgeComponent<HotwireDestination>>> = listOf(
        BridgeComponentFactory("stripe-payment", ::StripePaymentComponent),
        BridgeComponentFactory("stripe-onboarding", ::StripeOnboardingComponent)
    )
}

internal const val TAG = "BridgekitStripe"
