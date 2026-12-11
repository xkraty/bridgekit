require "test_helper"

module Bridgekit
  class PreviewTest < ActiveSupport::TestCase
    test "opens the link in the system's viewer" do
      assert_equal({ controller: "bridgekit--preview", action: "bridgekit--preview#open" }, Preview.data)
    end

    test "names the file when asked, keeping the link's own data" do
      data = Preview.data(filename: "ticket-42.pdf", data: { turbo: false, controller: "track" })

      assert_equal "bridgekit--preview track", data[:controller]
      assert_equal "ticket-42.pdf", data[:"bridgekit--preview-filename-value"]
      assert_equal false, data[:turbo]
    end
  end
end
