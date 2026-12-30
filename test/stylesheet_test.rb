require "test_helper"

# bridgekit.css hides an element marked data-bridgekit-requires="<name>"
# outside the shells that registered <name>. A component left out of that
# list shows its page-side element in browsers, where it does nothing.
class StylesheetTest < ActiveSupport::TestCase
  ROOT = File.expand_path("..", __dir__)
  CSS = File.read(File.join(ROOT, "app/assets/stylesheets/bridgekit.css"))
  # Web-only controllers: there is no native half to require.
  WEB_ONLY = %w[autocomplete-web click frame-segments pager-web section-index-web segments-swipe swipe].freeze

  def self.native_components
    index = File.read(File.join(ROOT, "app/javascript/bridgekit/index.js"))
    names = index.scan(/"bridgekit--([a-z-]+)":/).flatten - WEB_ONLY
    names + %w[confirm]
  end

  native_components.each do |name|
    test "hides data-bridgekit-requires=#{name} where the shell lacks #{name}" do
      assert_includes CSS, %(:root:not([data-bridge-components~="#{name}"]) [data-bridgekit-requires~="#{name}"])
    end
  end

  test "the list of components is read from index.js" do
    assert_operator self.class.native_components.size, :>=, 21
  end
end
