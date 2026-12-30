require "test_helper"

# Every demo page renders, in a browser and as the apps' user agents.
class PagesTest < ActionDispatch::IntegrationTest
  IOS = "Mozilla/5.0 (iPhone) bridgekit demo; Hotwire Native iOS; Turbo Native iOS; bridge-components: [title-menu scan]"

  test "the index lists every component" do
    get root_path
    assert_response :success
    DemoComponent.all.each { |component| assert_select "a[href=?]", component_path(component) }
  end

  test "every component page renders" do
    DemoComponent.all.each do |component|
      [ nil, IOS ].each do |agent|
        get component_path(component), headers: { "User-Agent" => agent.to_s }
        assert_response :success, "#{component.slug} as #{agent || 'a browser'}"
      end
    end
  end

  test "the app's status shows on a page" do
    get component_path("scan"), headers: { "User-Agent" => IOS }
    assert_select ".badge.ok", text: "iOS: registered"
    get component_path("verify"), headers: { "User-Agent" => IOS }
    assert_select ".badge.missing"
  end

  test "search at the bottom asks for the toolbar, with search's status and docs" do
    get component_path("search-bottom", q: "ap"), headers: { "User-Agent" => IOS.sub("scan", "search") }
    assert_select "[data-bridgekit--search-placement-value=toolbar] form[action=?]", component_path("search-bottom")
    assert_select "turbo-frame#fruits li", text: "Apple"
    assert_select "turbo-frame#fruits li", text: "Banana", count: 0
    assert_select ".badge.ok", text: "iOS: registered"
    assert_select "a[href$=?]", "docs/components/search.md"

    get component_path("search")
    assert_select "[data-bridgekit--search-placement-value]", count: 0
  end

  test "the Tabs page changes the layout's menu" do
    { "admin" => 5, "none" => 0, "main" => 2 }.each do |name, count|
      post menu_path, params: { name: name }
      follow_redirect!
      menu = JSON.parse(css_select("[data-controller='bridgekit--tabs']").first["data-bridgekit--tabs-menu-value"])
      assert_equal [ name, count ], [ menu["name"], menu["tabs"].size ]
    end
  end

  test "push stores the token it receives" do
    post notification_tokens_path, params: { notification_token: { token: "abc", platform: "apple", device: "iPhone", authorization: "granted" } }, as: :json
    assert_response :created
    assert_equal "abc", DemoController::TOKENS.first["token"]
  end

  test "sign-in shows the token's claims" do
    get component_path("sign-in")
    payload = Base64.urlsafe_encode64({ sub: "123", email: "rita@example.com", nonce: session[:sign_in_nonce] }.to_json, padding: false)
    post sign_in_path, params: { provider: "apple", id_token: "x.#{payload}.y" }
    follow_redirect!
    assert_select "dd", text: "\"rita@example.com\""
    assert_select "dd", text: "true"
  end

  test "a booking saved goes to its day, which the pager shows" do
    post bookings_path, params: { day: "2026-12-31", person: "Luis" }
    assert_redirected_to component_path("pager", day: "2026-12-31", person: "Luis")
    get "/configurations/ios_v1.json"
    rule = response.parsed_body["rules"].find { |rule| rule["properties"]["pager"] }
    assert_match Regexp.new(rule["patterns"].first), component_path("pager", day: "2026-12-31")
    assert_no_match Regexp.new(rule["patterns"].first), next_component_path("pager")
  end

  test "how full a month's days are" do
    get month_path("2026-12")
    assert_includes 0..1, response.parsed_body["2026-12-30"]
  end

  test "the sample files and the path configuration" do
    get sample_pdf_path
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF-1.4")
    get sample_ics_path
    assert_includes response.body, "BEGIN:VEVENT"
    get "/configurations/ios_v1.json"
    assert_equal "default", response.parsed_body["rules"].first["properties"]["context"]
  end

  test "the Stripe endpoints answer the app with JSON, and say when keys are missing" do
    post stripe_payment_path, as: :json
    assert_response :unprocessable_entity
    assert_match "STRIPE_SECRET_KEY", response.parsed_body["error"]

    post stripe_account_session_path, as: :json
    assert_response :unprocessable_entity
  end
end
