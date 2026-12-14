module Bridgekit
  # The strip of letters down the side of a long list, like iOS Contacts': tap
  # a letter to jump to its section, drag along the strip to scrub through
  # them, with a selection haptic per letter in the apps. Contract:
  # docs/components/section-index.md.
  #
  #   <%= render Bridgekit::SectionIndex.new(label: "Jump to a letter", class: "letters") do |index| %>
  #     <% index.with_entry title: "A", href: "#people-a" %>
  #     <% index.with_entry title: "B" %>                     <%# no one under B: shown dimmed, inert %>
  #     <% index.with_entry title: "#", href: "#people-other", label: "Other" %>
  #   <% end %>
  #
  # An entry with href: is a link to its section, so the strip works with no
  # JavaScript; one without is a dimmed, aria-hidden <span> that keeps the
  # strip's shape, and scrubbing over it lands on the nearest live entry.
  # Nothing renders when no entry is live. The look and the placement are the
  # app's, through class: (bridgekit only stops the strip scrolling the page).
  #
  # In the apps the strip is native (a narrow index on the trailing edge, as
  # in Contacts) and the page only scrolls; browsers, and app builds without
  # the component, get this <nav> as a web strip. Each jump plays haptic:
  # (nil for none): natively, or through the haptic component for the web strip.
  class SectionIndex < ViewComponent::Base
    CONTROLLER = "bridgekit--section-index"
    WEB_CONTROLLER = "bridgekit--section-index-web"

    # Each entry: a link to its section, or a dimmed placeholder. label: is
    # its accessible name ("Other" for "#"); the title is read otherwise.
    class Entry < ViewComponent::Base
      attr_reader :href

      def initialize(title:, href: nil, label: nil, **html_attributes)
        @title, @href, @label = title, href, label
        @data = { "#{CONTROLLER}-target": "entry" }.merge((html_attributes.delete(:data) || {}).to_h)
        @aria = (html_attributes.delete(:aria) || {}).to_h
        @html_attributes = html_attributes
      end

      def call
        if href
          tag.a(@title, href:, **@html_attributes, aria: @aria.merge({ label: @label }.compact), data: @data)
        else
          tag.span(@title, **@html_attributes, aria: @aria.merge(hidden: true), data: @data)
        end
      end
    end

    renders_many :entries, Entry

    def initialize(label:, haptic: :selection, **html_attributes)
      @label = label
      @haptic = haptic
      @html_attributes = html_attributes
    end

    def render?
      entries.any?(&:href)
    end

    def call
      tag.nav(safe_join(entries), **@html_attributes.except(:data, :aria),
              aria: (@html_attributes[:aria] || {}).to_h.merge(label: @label), data:)
    end

    private
      def data
        data = DataAttributes.merge(@html_attributes[:data], controller: WEB_CONTROLLER)
        data = DataAttributes.merge(data, controller: CONTROLLER, haptic: @haptic&.to_s)
        @haptic ? Haptic.data(@haptic, on: "#{WEB_CONTROLLER}:change", data:) : data
      end
  end
end
