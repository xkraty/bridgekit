package dev.bridgekit.stripe

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.appcompat.app.AppCompatActivity
import com.stripe.android.connect.AccountOnboardingListener
import com.stripe.android.connect.AccountOnboardingProps
import com.stripe.android.connect.EmbeddedComponentManager
import com.stripe.android.connect.FetchClientSecret
import com.stripe.android.connect.StripeComponentController
import com.stripe.android.connect.appearance.Appearance
import com.stripe.android.connect.appearance.Colors
import com.stripe.android.connect.appearance.CornerRadius
import dev.bridgekit.Bridgekit
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * The native half of "stripe-onboarding": Stripe Connect's account
 * onboarding (Connect embedded components), full screen over the page. The
 * web half is bridgekit--stripe-onboarding (rendered by
 * Bridgekit::StripeOnboarding); contract in docs/components/stripe-onboarding.md.
 *
 * Web → native:
 *   "present" { publishableKey, clientSecret, title?, fullTermsOfServiceUrl?,
 *               recipientTermsOfServiceUrl?, privacyPolicyUrl?,
 *               skipTermsOfServiceCollection?, collect?, futureRequirements?,
 *               requirements?, appearance? }
 *   "secret"  { clientSecret }  the answer to "needs-secret" (null: none)
 * Native → web, replies to "present":
 *   { status: "needs-secret" }  Stripe asks for a fresh Account Session
 *   { status: "exited" | "failed" | "unavailable", error? }
 *
 * Stripe's controller must be created in an activity whose onCreate called
 * EmbeddedComponentManager.onActivityCreate, so it lives in
 * [StripeOnboardingActivity], an invisible activity of this library's. The
 * client secrets reach it through [StripeOnboarding.sessions], in memory.
 */
class StripeOnboardingComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var session: StripeOnboarding.Session? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onReceive(message: Message) {
        when (message.event) {
            "present" -> present(message)
            "secret" -> session?.secrets?.supply(StripeMessages.decode(OnboardingSecret.serializer(), message.jsonData, "secret")?.clientSecret)
            else -> Log.w(TAG, "Unknown stripe-onboarding event: ${message.event}")
        }
    }

    private fun present(message: Message) {
        fun answer(reply: StripeReply) {
            replyWith(message.replacing(jsonData = reply.toJson()))
        }
        if (session != null) return
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val request = StripeMessages.onboarding(message.jsonData) ?: return answer(StripeReply("failed", "unreadable request"))

        val id = UUID.randomUUID().toString()
        val secrets = StripeOnboarding.Secrets(request.clientSecret) {
            main.post { answer(StripeReply("needs-secret")) }
        }
        val session = StripeOnboarding.Session(request, secrets)
        this.session = session
        StripeOnboarding.sessions[id] = session

        val intent = Intent(activity, StripeOnboardingActivity::class.java).putExtra(StripeHost.EXTRA_SESSION, id)
        StripeHost.launch(activity, intent, "bridgekit-stripe-onboarding") { reply ->
            StripeOnboarding.sessions.remove(id)
            secrets.supply(null)
            this.session = null
            answer(reply)
        }
    }
}

/**
 * Hosts Connect's onboarding: hooks the manager into its onCreate, as Stripe
 * requires, shows the controller once and finishes when it is dismissed.
 */
class StripeOnboardingActivity : AppCompatActivity() {
    private var finished = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        EmbeddedComponentManager.onActivityCreate(this)
        val session = intent.getStringExtra(StripeHost.EXTRA_SESSION)?.let { StripeOnboarding.sessions[it] }
            ?: return end(StripeReply("failed", "the onboarding session was lost"))

        val request = session.request
        val controller = session.manager(this).createAccountOnboardingController(this, request.title, StripeOnboarding.props(request))
        controller.listener = object : AccountOnboardingListener {
            override fun onLoadError(error: Throwable) {
                // Stripe shows its own error and may report it more than
                // once; the page hears it when the person closes the screen.
                session.loadError = error.message ?: error.javaClass.simpleName
            }
        }
        controller.onDismissListener = StripeComponentController.OnDismissListener {
            if (!isChangingConfigurations) end(session.loadError?.let { StripeReply("failed", it) } ?: StripeReply("exited"))
        }
        if (savedInstanceState == null) controller.show()
    }

    private fun end(reply: StripeReply) {
        if (finished) return
        finished = true
        StripeHost.finish(this, reply)
    }
}

internal object StripeOnboarding {
    /** The onboardings under way, by the id their activity is started with. */
    val sessions = ConcurrentHashMap<String, Session>()

    /** One onboarding: its request, its secrets, and Stripe's manager once made. */
    class Session(val request: OnboardingRequest, val secrets: Secrets) {
        @Volatile var loadError: String? = null
        private var manager: EmbeddedComponentManager? = null

        /** One manager for the whole onboarding, across the activity's recreations. */
        fun manager(context: Context): EmbeddedComponentManager = manager ?: EmbeddedComponentManager(
            publishableKey = request.publishableKey,
            fetchClientSecret = object : FetchClientSecret {
                override suspend fun invoke(): String? = secrets.next()
            },
            appearance = appearance(request.appearance) { Bridgekit.color(context, it) }
        ).also { manager = it }
    }

    /**
     * Client secrets for Stripe: the first one given, then each from the
     * page on request. Waiters share one request; one unanswered within
     * [timeoutMillis] gets null, which Stripe shows as its error.
     */
    class Secrets(first: String, private val timeoutMillis: Long = 30_000, private val ask: () -> Unit) {
        private var first: String? = first
        private var pending: CompletableDeferred<String?>? = null

        suspend fun next(): String? {
            val waiting = synchronized(this) {
                first?.let { secret ->
                    first = null
                    return secret
                }
                pending ?: CompletableDeferred<String?>().also {
                    pending = it
                    ask()
                }
            }
            val secret = withTimeoutOrNull(timeoutMillis) { waiting.await() }
            synchronized(this) { if (pending === waiting) pending = null }
            return secret
        }

        fun supply(secret: String?) {
            val waiting = synchronized(this) { pending.also { pending = null } }
            waiting?.complete(secret?.takeIf { it.isNotEmpty() })
        }
    }

    fun props(request: OnboardingRequest): AccountOnboardingProps {
        val requirements = request.requirements?.let { requirements ->
            when {
                !requirements.only.isNullOrEmpty() -> AccountOnboardingProps.RequirementsOption.only(requirements.only)
                !requirements.exclude.isNullOrEmpty() -> AccountOnboardingProps.RequirementsOption.exclude(requirements.exclude)
                else -> null
            }
        }
        val options = AccountOnboardingProps.CollectionOptions(
            fields = when (request.collect) {
                "eventually_due" -> AccountOnboardingProps.FieldOption.EVENTUALLY_DUE
                "currently_due" -> AccountOnboardingProps.FieldOption.CURRENTLY_DUE
                else -> null
            },
            futureRequirements = when (request.futureRequirements) {
                "include" -> AccountOnboardingProps.FutureRequirementOption.INCLUDE
                "omit" -> AccountOnboardingProps.FutureRequirementOption.OMIT
                else -> null
            },
            requirements = requirements
        )
        return AccountOnboardingProps(
            fullTermsOfServiceUrl = request.fullTermsOfServiceUrl,
            recipientTermsOfServiceUrl = request.recipientTermsOfServiceUrl,
            privacyPolicyUrl = request.privacyPolicyUrl,
            skipTermsOfServiceCollection = request.skipTermsOfServiceCollection,
            collectionOptions = options
        )
    }

    /** [color] reads a colour name as Bridgekit.color does. */
    fun appearance(request: StripeAppearance?, color: (String?) -> Int?): Appearance {
        val builder = Appearance.Builder()
        if (request == null) return builder.build()
        builder.colors(
            Colors.Builder()
                .primary(color(request.primary))
                .background(color(request.background))
                .text(color(request.text))
                .secondaryText(color(request.secondaryText))
                .danger(color(request.danger))
                .border(color(request.border))
                .build()
        )
        request.cornerRadius?.let { builder.cornerRadius(CornerRadius.Builder().base(it).build()) }
        return builder.build()
    }
}
