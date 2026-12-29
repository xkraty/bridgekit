module Bridgekit
  # Sections of one thing (a contact's Profile / History / Purchases) in a
  # bar right under the title, which stays: Segments takes the title's place
  # instead. Contract: docs/components/segments-bar.md.
  #
  #   <%= render Bridgekit::SegmentsBar.new(label: "Contact", frame: "section") do |segments| %>
  #     <% segments.with_item title: "Profile", href: contact_path(@contact), selected: true %>
  #     <% segments.with_item title: "History", href: contact_path(@contact, section: "history") %>
  #   <% end %>
  #   <%= turbo_frame_tag "section" do %>...<% end %>
  #
  # Same options as Segments, frame: included. A component of its own, so an
  # app build from before it keeps the web version.
  class SegmentsBar < Segments
    LIMIT = 5

    def self.bridge_controller
      "bridgekit--segments-bar"
    end

    private
      # Another section starts at its top, not where the last one was left.
      def root_attributes
        super.tap do |attributes|
          attributes[:data]["bridgekit--frame-segments-from-top-value"] = true if @frame
        end
      end
  end
end
