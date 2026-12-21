# frozen_string_literal: true

# rubocop:disable Gitlab/BoundedContexts -- reuse the existing Atlassian module namespace
module Atlassian
  module Forge
    # Splits a setting value into Forge app ARIs. Commas and whitespace separate them.
    module AppIds
      SEPARATOR = /[\s,]+/

      def self.parse(value)
        value.to_s.split(SEPARATOR).compact_blank
      end
    end
  end
end
# rubocop:enable Gitlab/BoundedContexts
