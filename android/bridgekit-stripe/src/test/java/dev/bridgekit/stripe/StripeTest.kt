package dev.bridgekit.stripe

import com.stripe.android.connect.AccountOnboardingProps
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class StripeTest {
    @Test
    fun readsThePaymentSheetTheServerSent() {
        val request = StripeMessages.payment(
            """{"publishableKey":"pk_test_1","stripeAccount":"acct_1","paymentIntent":"pi_secret","merchantName":"Agendyo",
                "customer":{"id":"cus_1","session":"cuss_secret"},"googlePay":{"countryCode":"ES","currencyCode":"EUR","test":true},
                "applePay":{"merchantId":"m","countryCode":"ES"},"billing":{"name":"Rita","address":{"country":"ES"}},
                "appearance":{"primary":"#4f46e5","cornerRadius":12},"unknown":1}"""
        )!!

        assertEquals("pk_test_1", request.publishableKey)
        assertEquals("acct_1", request.stripeAccount)
        assertEquals("pi_secret", request.paymentIntent)
        assertEquals(PaymentRequest.Customer("cus_1", session = "cuss_secret"), request.customer)
        assertEquals(PaymentRequest.GooglePay("ES", "EUR", test = true), request.googlePay)
        assertEquals("ES", request.billing?.address?.country)
        assertEquals(12f, request.appearance?.cornerRadius)
    }

    @Test
    fun anUnreadableRequestIsNull() {
        assertNull(StripeMessages.payment("""{"paymentIntent":"pi"}"""))
        assertNull(StripeMessages.onboarding("not json"))
        assertNull(StripeMessages.payment(null))
    }

    @Test
    fun repliesLeaveOutAMissingError() {
        assertEquals("""{"status":"completed"}""", StripeReply("completed").toJson())
        assertEquals("""{"status":"failed","error":"offline"}""", StripeReply("failed", "offline").toJson())
    }

    @Test
    fun onboardingPropsFromTheRequest() {
        val request = StripeMessages.onboarding(
            """{"publishableKey":"pk","clientSecret":"accs","title":"Payouts","privacyPolicyUrl":"https://x.test/privacy",
                "collect":"eventually_due","futureRequirements":"include","requirements":{"only":["external_account"]}}"""
        )!!

        val props = StripeOnboarding.props(request)
        assertEquals("Payouts", request.title)
        assertEquals("https://x.test/privacy", props.privacyPolicyUrl)
        assertEquals(AccountOnboardingProps.FieldOption.EVENTUALLY_DUE, props.collectionOptions?.fields)
        assertEquals(AccountOnboardingProps.FutureRequirementOption.INCLUDE, props.collectionOptions?.futureRequirements)

        val plain = StripeOnboarding.props(StripeMessages.onboarding("""{"publishableKey":"pk","clientSecret":"s"}""")!!)
        assertNull(plain.collectionOptions?.fields)
    }

    @Test
    fun theFirstSecretThenOnesFromThePage() = runTest {
        var asked = 0
        val secrets = StripeOnboarding.Secrets("accs_1") { asked++ }

        assertEquals("accs_1", secrets.next())
        assertEquals(0, asked)

        val second = async { secrets.next() }
        yield()
        assertEquals(1, asked)
        secrets.supply("accs_2")
        assertEquals("accs_2", second.await())
    }

    @Test
    fun noAnswerInTimeIsNoSecret() = runTest {
        val secrets = StripeOnboarding.Secrets("accs_1", timeoutMillis = 50) {}
        secrets.next()
        assertNull(secrets.next())
    }
}
