require "test_helper"

module Bridgekit
  class SearchTest < ViewComponent::TestCase
    test "wraps the app's form in the search controller" do
      render_inline(Search.new) { %(<form action="/people"><input type="search" name="q"></form>).html_safe }

      assert_selector "div[data-controller='bridgekit--search'] form[action='/people'] input[type='search'][name='q']"
      assert_no_selector "[data-bridgekit--search-frame-value], [data-bridgekit--search-delay-value]"
    end

    test "frame: and delay: ride on the wrapper" do
      render_inline(Search.new(frame: "people", delay: 150)) { "form" }

      assert_selector "div[data-bridgekit--search-frame-value='people'][data-bridgekit--search-delay-value='150']"
    end

    test "placement: rides on the wrapper when it isn't the title" do
      render_inline(Search.new(placement: :toolbar)) { "form" }
      assert_selector "div[data-bridgekit--search-placement-value='toolbar']"

      render_inline(Search.new) { "form" }
      assert_no_selector "[data-bridgekit--search-placement-value]"

      assert_raises(ArgumentError) { Search.new(placement: :bottom) }
    end

    test "keeps the caller's own data and attributes" do
      render_inline(Search.new(id: "search", class: "mb-2", data: { controller: "filters", action: "bridgekit--search:query->filters#apply" })) { "form" }

      assert_selector "div#search.mb-2[data-controller='bridgekit--search filters'][data-action='bridgekit--search:query->filters#apply']"
    end
  end
end
