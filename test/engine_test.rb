require "test_helper"

class EngineTest < ActiveSupport::TestCase
  test "joins bridgekit's pins to the app's importmap" do
    imports = JSON.parse(Rails.application.importmap.to_json(resolver: ActionController::Base.helpers))["imports"]

    assert_match %r{/assets/bridgekit/index-\w+\.js}, imports["bridgekit"]
    assert_match %r{/assets/bridgekit/controllers/title_menu_controller-\w+\.js}, imports["bridgekit/controllers/title_menu_controller"]
    assert_match %r{/assets/bridgekit/controllers/segments_controller-\w+\.js}, imports["bridgekit/controllers/segments_controller"]
    assert_match %r{/assets/bridgekit/controllers/click_controller-\w+\.js}, imports["bridgekit/controllers/click_controller"]
    assert_match %r{/assets/bridgekit/helpers/items-\w+\.js}, imports["bridgekit/helpers/items"]
    assert_match %r{/assets/bridgekit/confirm-\w+\.js}, imports["bridgekit/confirm"]
    assert_match %r{/assets/bridgekit/controllers/contact_picker_controller-\w+\.js}, imports["bridgekit/controllers/contact_picker_controller"]
    assert_match %r{/assets/bridgekit/helpers/contacts-\w+\.js}, imports["bridgekit/helpers/contacts"]
    assert_match %r{/assets/bridgekit/controllers/contacts_controller-\w+\.js}, imports["bridgekit/controllers/contacts_controller"]
    assert_match %r{/assets/bridgekit/helpers/address_book-\w+\.js}, imports["bridgekit/helpers/address_book"]
  end

  test "serves the stylesheet" do
    assert_match %r{/assets/bridgekit-\w+\.css}, ActionController::Base.helpers.stylesheet_path("bridgekit")
  end
end
