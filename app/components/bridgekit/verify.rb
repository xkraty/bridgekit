module Bridgekit
  # Asks for Face ID, Touch ID or the phone's passcode before a link, a
  # button or a form goes ahead. Contract: docs/components/verify.md.
  #
  #   <%= link_to "Show card number", card_path, data: Bridgekit::Verify.data(reason: "Show your card number") %>
  #   <%= button_to "Delete account", account_path, method: :delete,
  #         form: { data: Bridgekit::Verify.data(reason: "Delete your account", on: :submit) } %>
  #
  # on: :click (a link or a button) or :submit (a form). strict: true stops
  # the action on a phone without a passcode, where it would otherwise go
  # ahead. Browsers go ahead without asking, so this is a convenience: the
  # server checks what it always checks.
  module Verify
    CONTROLLER = "bridgekit--verify"
    EVENTS = %i[click submit].freeze

    def self.data(reason:, on: :click, strict: false, data: nil)
      raise ArgumentError, "Verify runs on :click or :submit, not #{on.inspect}" unless EVENTS.include?(on.to_sym)
      raise ArgumentError, "Verify needs a reason, shown in the system prompt" if reason.blank?

      DataAttributes.merge(data, controller: CONTROLLER, action: "#{on}->#{CONTROLLER}##{on}",
                                 reason: reason, strict: (true if strict))
    end
  end
end
