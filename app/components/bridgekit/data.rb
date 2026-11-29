module Bridgekit
  # Adds a bridgekit controller (and its actions and values) to an element's
  # data: hash, keeping the controllers and actions the caller already put
  # there. Shared by the components that attach to an element of the app's.
  module Data
    def self.merge(data, controller:, action: nil, **values)
      data = (data || {}).to_h
      data.merge(
        controller: join(controller, data[:controller]),
        action: join(action, data[:action]),
        **values.compact.transform_keys { |name| :"#{controller}-#{name.to_s.dasherize}-value" }
      ).compact
    end

    def self.join(*tokens)
      tokens.compact_blank.join(" ").presence
    end
  end
end
