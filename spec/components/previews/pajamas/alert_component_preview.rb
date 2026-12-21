# frozen_string_literal: true

module Pajamas
  class AlertComponentPreview < ViewComponent::Preview
    # @param title text
    # @param body text
    # @param dismissible toggle
    # @param variant select {{ Pajamas::AlertComponent::VARIANT_ICONS.keys }}
    # @param primary_action_text text
    # @param secondary_action_text text
    def default(
      title: "Alert title (optional)",
      body: "Alert message goes here.",
      dismissible: true,
      variant: :info,
      primary_action_text: nil,
      secondary_action_text: nil
    )
      render(Pajamas::AlertComponent.new(
        title: title,
        dismissible: dismissible,
        variant: variant.to_sym
      )) do |c|
        c.with_body { body } if body
        c.with_primary_action(href: '#') { primary_action_text } if primary_action_text.present?
        c.with_secondary_action(href: '#') { secondary_action_text } if secondary_action_text.present?
      end
    end
  end
end
