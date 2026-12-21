# frozen_string_literal: true

module Ci
  # Key contract shared by persisted CI/CD variables (via Ci::HasVariable) and
  # Ci::PipelineVariableItem. Works with both ActiveRecord and ActiveModel.
  module HasVariableKey
    extend ActiveSupport::Concern

    MAX_KEY_LENGTH = 255
    KEY_FORMAT = /\A[a-zA-Z0-9_]+\z/

    included do
      validates :key,
        presence: true,
        length: { maximum: MAX_KEY_LENGTH },
        format: { with: KEY_FORMAT,
                  message: "can contain only letters, digits and '_'." }

      def key=(new_key)
        super(new_key.to_s.strip)
      end
    end
  end
end
