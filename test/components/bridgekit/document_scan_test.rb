require "test_helper"

module Bridgekit
  class DocumentScanTest < ViewComponent::TestCase
    test "renders a button the document-scan controller owns" do
      render_inline DocumentScan.new(label: "Scan receipt", input: "#expense_receipt", filename: "receipt")

      button = page.find("button[type='button'][data-controller='bridgekit--document-scan'][data-action='bridgekit--document-scan#scan']", text: "Scan receipt")
      assert_equal "#expense_receipt", button["data-bridgekit--document-scan-input-value"]
      assert_equal "receipt", button["data-bridgekit--document-scan-filename-value"]
      assert_nil button["data-bridgekit--document-scan-format-value"]
    end

    test "sends jpeg when asked, and keeps the caller's data" do
      render_inline DocumentScan.new(label: "Scan", format: :jpeg, data: { controller: "upload" })

      assert_selector "button[data-controller='bridgekit--document-scan upload'][data-bridgekit--document-scan-format-value='jpeg']"
    end

    test "refuses other formats" do
      assert_raises(ArgumentError) { DocumentScan.new(format: :png) }
    end
  end
end
