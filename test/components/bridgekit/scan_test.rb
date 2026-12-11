require "test_helper"

module Bridgekit
  class ScanTest < ViewComponent::TestCase
    test "renders a button the scan controller owns" do
      render_inline Scan.new(label: "Scan ticket", field: "#ticket_code")

      assert_selector "button[type='button'][data-controller='bridgekit--scan'][data-action='bridgekit--scan#scan']", text: "Scan ticket"
      assert_selector "button[data-bridgekit--scan-field-value='#ticket_code']"
    end

    test "sends formats, submit and visit only when given" do
      render_inline Scan.new(label: "Scan", formats: %w[ean13 qr], submit: true, visit: true)

      button = page.find("button")
      assert_equal %w[ean13 qr], JSON.parse(button["data-bridgekit--scan-formats-value"])
      assert_equal "true", button["data-bridgekit--scan-submit-value"]
      assert_equal "true", button["data-bridgekit--scan-visit-value"]

      render_inline Scan.new(label: "Scan")
      button = page.find("button")
      assert_nil button["data-bridgekit--scan-formats-value"]
      assert_nil button["data-bridgekit--scan-submit-value"]
      assert_nil button["data-bridgekit--scan-field-value"]
    end

    test "a block is the button's content, and the caller's data is kept" do
      render_inline(Scan.new(class: "btn", data: { controller: "tooltip", action: "mouseenter->tooltip#show" })) { "<svg></svg> Scan".html_safe }

      assert_selector "button.btn[data-controller='bridgekit--scan tooltip'] svg"
      assert_selector "button[data-action='bridgekit--scan#scan mouseenter->tooltip#show']", text: "Scan"
    end

    test "refuses formats it can't read" do
      assert_raises(ArgumentError) { Scan.new(label: "x", formats: %i[qr vhs]) }
    end
  end
end
