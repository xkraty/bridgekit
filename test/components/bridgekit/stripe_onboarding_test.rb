require "test_helper"

module Bridgekit
  class StripeOnboardingTest < ViewComponent::TestCase
    test "renders a form posting to url:, hidden outside the app" do
      render_inline StripeOnboarding.new(url: "/stripe/account_session", return_url: "/payouts", label: "Set up payouts")

      assert_selector "form[action='/stripe/account_session'][method='post'][data-controller='bridgekit--stripe-onboarding'][data-bridgekit-requires='stripe-onboarding']"
      assert_selector "form[data-action='submit->bridgekit--stripe-onboarding#open'][data-bridgekit--stripe-onboarding-return-url-value='/payouts']"
      assert_selector "form button[type='submit']", text: "Set up payouts"
    end

    test "a block is the button's content" do
      render_inline(StripeOnboarding.new(url: "/s", fallback: true)) { "Get paid" }

      assert_selector "button", text: "Get paid"
      assert_nil page.find("form")["data-bridgekit-requires"]
    end

    test "session: the JSON the apps read" do
      account_session = Struct.new(:client_secret).new("accs_secret_1")
      session = StripeOnboarding.session(publishable_key: "pk", account_session:, title: "Payouts",
                                         privacy_policy_url: "https://example.com/privacy", collect: :eventually_due,
                                         future_requirements: :include, only: %w[external_account], appearance: { danger: "#d33" })

      assert_equal({ "publishableKey" => "pk", "clientSecret" => "accs_secret_1", "title" => "Payouts",
                     "privacyPolicyUrl" => "https://example.com/privacy", "collect" => "eventually_due",
                     "futureRequirements" => "include", "requirements" => { "only" => [ "external_account" ] },
                     "appearance" => { "danger" => "#d33" } }, session)
    end

    test "session: refuses unknown options" do
      assert_raises(ArgumentError) { StripeOnboarding.session(publishable_key: "pk", account_session: "s", collect: :all) }
      assert_raises(ArgumentError) { StripeOnboarding.session(publishable_key: "pk", account_session: "s", only: [ "a" ], exclude: [ "b" ]) }
    end
  end
end
