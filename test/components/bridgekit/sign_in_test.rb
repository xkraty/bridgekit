require "test_helper"

module Bridgekit
  class SignInTest < ViewComponent::TestCase
    test "renders a form posting to the server with a submit button" do
      render_inline SignIn.new(provider: :apple, url: "/native_session", label: "Sign in with Apple", class: "btn")

      assert_selector "form[action='/native_session'][method='post'][data-controller='bridgekit--sign-in'][data-bridgekit-requires='sign-in']"
      assert_selector "form[data-action='submit->bridgekit--sign-in#signIn'][data-bridgekit--sign-in-provider-value='apple']"
      assert_selector "form button[type='submit'].btn", text: "Sign in with Apple"
    end

    test "sends the nonce and scope only when given" do
      render_inline SignIn.new(provider: "google", url: "/s", label: "Google", nonce: "n-123", scope: :session)

      form = page.find("form")
      assert_equal "n-123", form["data-bridgekit--sign-in-nonce-value"]
      assert_equal "session", form["data-bridgekit--sign-in-scope-value"]

      render_inline SignIn.new(provider: :google, url: "/s", label: "Google")
      assert_nil page.find("form")["data-bridgekit--sign-in-nonce-value"]
    end

    test "a block is the button's content; form: goes on the form" do
      render_inline(SignIn.new(provider: :google, url: "/s", form: { class: "social", data: { turbo_frame: "_top", bridgekit_requires: "x" } })) do
        "<img src='g.svg'> Continue with Google".html_safe
      end

      assert_selector "form.social[data-turbo-frame='_top'][data-bridgekit-requires='sign-in x'] button img"
      assert_selector "button", text: "Continue with Google"
    end

    test "refuses providers it can't sign in with" do
      assert_raises(ArgumentError) { SignIn.new(provider: :facebook, url: "/s") }
    end
  end
end
