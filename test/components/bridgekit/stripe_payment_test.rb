require "test_helper"

module Bridgekit
  class StripePaymentTest < ViewComponent::TestCase
    test "renders a form posting to url: with a submit button, hidden outside the app" do
      render_inline StripePayment.new(url: "/orders/1/payment", success_url: "/orders/1", label: "Pay €12", class: "btn")

      assert_selector "form[action='/orders/1/payment'][method='post'][data-controller='bridgekit--stripe-payment'][data-bridgekit-requires='stripe-payment']"
      assert_selector "form[data-action='submit->bridgekit--stripe-payment#pay'][data-bridgekit--stripe-payment-success-url-value='/orders/1']"
      assert_selector "form button[type='submit'].btn", text: "Pay €12"
    end

    test "params: become hidden fields; fallback: keeps the form in browsers" do
      render_inline StripePayment.new(url: "/pay", label: "Pay", params: { plan: "pro", seats: 3 }, fallback: true,
                                      form: { class: "pay", data: { turbo: false } })

      form = page.find("form.pay")
      assert_nil form["data-bridgekit-requires"]
      assert_equal "false", form["data-turbo"]
      assert_selector "input[type='hidden'][name='plan'][value='pro']", visible: false
      assert_selector "input[type='hidden'][name='seats'][value='3']", visible: false
    end

    test "sheet: the JSON the apps read, from strings or Stripe objects" do
      intent = Struct.new(:id, :client_secret).new("pi_1", "pi_1_secret_x")
      customer = Struct.new(:id).new("cus_1")
      key = Struct.new(:id, :secret).new("ephkey_1", "ek_test_1")

      sheet = StripePayment.sheet(publishable_key: "pk_test_1", payment_intent: intent, customer:, ephemeral_key: key,
                                  merchant_name: "Agendyo", apple_pay: { merchant_id: "merchant.x", country_code: "ES" },
                                  google_pay: { country_code: "ES", test: true }, appearance: { primary: "#4f46e5", corner_radius: 12 })

      assert_equal({ "publishableKey" => "pk_test_1", "paymentIntent" => "pi_1_secret_x",
                     "customer" => { "id" => "cus_1", "ephemeralKey" => "ek_test_1" }, "merchantName" => "Agendyo",
                     "applePay" => { "merchantId" => "merchant.x", "countryCode" => "ES" },
                     "googlePay" => { "countryCode" => "ES", "test" => true },
                     "appearance" => { "primary" => "#4f46e5", "cornerRadius" => 12 } }, sheet)
    end

    test "sheet: setup intents and customer sessions" do
      sheet = StripePayment.sheet(publishable_key: "pk", setup_intent: "seti_1_secret", customer: "cus_1",
                                  customer_session: "cuss_secret", style: :dark)

      assert_equal "seti_1_secret", sheet["setupIntent"]
      assert_equal({ "id" => "cus_1", "session" => "cuss_secret" }, sheet["customer"])
      assert_equal "dark", sheet["style"]
    end

    test "sheet: refuses what can't open a sheet" do
      assert_raises(ArgumentError) { StripePayment.sheet(publishable_key: "pk") }
      assert_raises(ArgumentError) { StripePayment.sheet(publishable_key: "pk", payment_intent: "a", setup_intent: "b") }
      assert_raises(ArgumentError) { StripePayment.sheet(publishable_key: "pk", payment_intent: "a", customer: "cus_1") }
      assert_raises(ArgumentError) { StripePayment.sheet(publishable_key: "pk", payment_intent: "a", appearance: { font: "x" }) }
    end
  end
end
