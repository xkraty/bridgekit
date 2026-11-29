module Bridgekit
  # Adds a bridgekit controller (and its actions and values) to an element's
  # data: hash, keeping the controllers and actions the caller already put
  # there. Shared by the components that attach to an element of the app's.
  module DataAttributes
    def self.merge(data, controller:, action: nil, **values)
      data = (data || {}).to_h
      data.merge(
        controller: join(controller, data[:controller]),
        action: join(action, data[:action]),
        **values.compact.transform_keys { |name| :"#{controller}-#{name.to_s.dasherize}-value" }
      ).compact
    end

    # An id of its own for each render of an element that acts once when it
    # connects (a toast, a haptic or review on connect). A Turbo morph
    # matches elements by id: with a new one the element is replaced, so it
    # connects and acts again, rather than being kept and staying quiet.
    def self.fresh_id(name)
      "bridgekit-#{name}-#{SecureRandom.hex(6)}"
    end

    def self.join(*tokens)
      tokens.compact_blank.join(" ").presence
    end
  end
end
