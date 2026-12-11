require "test_helper"

module Bridgekit
  class VerifyTest < ActiveSupport::TestCase
    test "holds a click with the reason shown in the prompt" do
      assert_equal({ controller: "bridgekit--verify", action: "click->bridgekit--verify#click",
                     "bridgekit--verify-reason-value": "Show your card number" },
                   Verify.data(reason: "Show your card number"))
    end

    test "holds a form's submit, strictly when asked, keeping the element's own data" do
      data = Verify.data(reason: "Delete your account", on: :submit, strict: true,
                         data: { controller: "form", action: "turbo:submit-end->form#done", turbo_confirm: "Sure?" })

      assert_equal "bridgekit--verify form", data[:controller]
      assert_equal "submit->bridgekit--verify#submit turbo:submit-end->form#done", data[:action]
      assert_equal true, data[:"bridgekit--verify-strict-value"]
      assert_equal "Sure?", data[:turbo_confirm]
    end

    test "refuses other events and a missing reason" do
      assert_raises(ArgumentError) { Verify.data(reason: "x", on: :hover) }
      assert_raises(ArgumentError) { Verify.data(reason: "") }
    end
  end
end
