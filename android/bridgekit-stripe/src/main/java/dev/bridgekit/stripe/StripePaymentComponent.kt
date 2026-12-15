package dev.bridgekit.stripe

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import com.stripe.android.PaymentConfiguration
import com.stripe.android.paymentsheet.PaymentSheet
import com.stripe.android.paymentsheet.PaymentSheetResult
import dev.bridgekit.Bridgekit
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "stripe-payment": Stripe's PaymentSheet over the page,
 * with what the server answered. The web half is bridgekit--stripe-payment
 * (rendered by Bridgekit::StripePayment); contract in
 * docs/components/stripe-payment.md.
 *
 * Web → native:
 *   "pay"  { publishableKey, stripeAccount?, paymentIntent | setupIntent,
 *            customer?, merchantName?, buttonLabel?, style?,
 *            delayedPaymentMethods?, billing?, googlePay?, appearance? }
 * Native → web, the reply:
 *   { status: "completed" | "canceled" | "failed" | "unavailable", error? }
 *
 * PaymentSheet must be created in an activity's onCreate, so the sheet is
 * shown from [StripePaymentActivity], an invisible activity of this
 * library's, which answers when the sheet closes.
 */
class StripePaymentComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var paying = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "pay" -> pay(message)
            else -> Log.w(TAG, "Unknown stripe-payment event: ${message.event}")
        }
    }

    private fun pay(message: Message) {
        fun answer(reply: StripeReply) {
            paying = false
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        if (paying) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val request = StripeMessages.payment(message.jsonData) ?: return answer(StripeReply("failed", "unreadable request"))
        if (request.paymentIntent == null && request.setupIntent == null) return answer(StripeReply("failed", "no client secret"))

        paying = true
        val intent = Intent(activity, StripePaymentActivity::class.java).putExtra(StripeHost.EXTRA_REQUEST, message.jsonData)
        StripeHost.launch(activity, intent, "bridgekit-stripe-payment", ::answer)
    }
}

/**
 * Hosts PaymentSheet: builds it in onCreate, as Stripe requires, presents
 * it once, and finishes with the sheet's outcome.
 */
class StripePaymentActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val request = StripeMessages.payment(intent.getStringExtra(StripeHost.EXTRA_REQUEST))
            ?: return StripeHost.finish(this, StripeReply("failed", "unreadable request"))

        // Built on every onCreate: after a rotation the new sheet hears the result.
        val sheet = PaymentSheet.Builder { result -> StripeHost.finish(this, StripePayment.reply(result)) }.build(this)
        if (savedInstanceState != null) return

        PaymentConfiguration.init(applicationContext, request.publishableKey, request.stripeAccount)
        val configuration = StripePayment.configuration(this, request)
        when {
            request.paymentIntent != null -> sheet.presentWithPaymentIntent(request.paymentIntent, configuration)
            request.setupIntent != null -> sheet.presentWithSetupIntent(request.setupIntent, configuration)
            else -> StripeHost.finish(this, StripeReply("failed", "no client secret"))
        }
    }
}

/** The request as PaymentSheet's configuration, apart from the activity so it can be tested. */
internal object StripePayment {
    fun configuration(context: Context, request: PaymentRequest): PaymentSheet.Configuration {
        val label = request.merchantName ?: context.applicationInfo.loadLabel(context.packageManager).toString()
        val builder = PaymentSheet.Configuration.Builder(label)
            .allowsDelayedPaymentMethods(request.delayedPaymentMethods ?: false)

        request.buttonLabel?.let { builder.primaryButtonLabel(it) }
        request.customer?.let { customer ->
            when {
                customer.session != null ->
                    builder.customer(PaymentSheet.CustomerConfiguration.createWithCustomerSession(customer.id, customer.session))
                customer.ephemeralKey != null ->
                    builder.customer(PaymentSheet.CustomerConfiguration(customer.id, customer.ephemeralKey))
            }
        }
        request.googlePay?.let { google ->
            val environment = if (google.test) PaymentSheet.GooglePayConfiguration.Environment.Test
                              else PaymentSheet.GooglePayConfiguration.Environment.Production
            builder.googlePay(PaymentSheet.GooglePayConfiguration(environment, google.countryCode, google.currencyCode))
        }
        request.billing?.let { billing ->
            val address = billing.address?.let {
                PaymentSheet.Address(city = it.city, country = it.country, line1 = it.line1, line2 = it.line2,
                                     postalCode = it.postalCode, state = it.state)
            }
            builder.defaultBillingDetails(PaymentSheet.BillingDetails(address = address, email = billing.email,
                                                                      name = billing.name, phone = billing.phone))
        }
        builder.appearance(appearance(request.appearance, request.style) { Bridgekit.color(context, it) })
        return builder.build()
    }

    /** [color] reads a colour name as Bridgekit.color does. */
    fun appearance(request: StripeAppearance?, style: String?, color: (String?) -> Int?): PaymentSheet.Appearance {
        fun PaymentSheet.Colors.Builder.colored(request: StripeAppearance?): PaymentSheet.Colors {
            if (request != null) {
                color(request.primary)?.let { primary(it) }
                color(request.background)?.let { surface(it) }
                color(request.text)?.let { onSurface(it); onComponent(it) }
                color(request.secondaryText)?.let { subtitle(it) }
                color(request.danger)?.let { error(it) }
                color(request.border)?.let { componentBorder(it) }
            }
            return build()
        }
        val builder = PaymentSheet.Appearance.Builder()
            .colorsLight(PaymentSheet.Colors.Builder.light().colored(request))
            .colorsDark(PaymentSheet.Colors.Builder.dark().colored(request))
            .themeMode(
                when (style) {
                    "light" -> PaymentSheet.ThemeMode.AlwaysLight
                    "dark" -> PaymentSheet.ThemeMode.AlwaysDark
                    else -> PaymentSheet.ThemeMode.Automatic
                }
            )
        request?.cornerRadius?.let { builder.shapes(PaymentSheet.Shapes.Builder().cornerRadiusDp(it).build()) }
        return builder.build()
    }

    fun reply(result: PaymentSheetResult): StripeReply = when (result) {
        is PaymentSheetResult.Completed -> StripeReply("completed")
        is PaymentSheetResult.Canceled -> StripeReply("canceled")
        is PaymentSheetResult.Failed -> StripeReply("failed", result.error.message ?: result.error.javaClass.simpleName)
    }
}
