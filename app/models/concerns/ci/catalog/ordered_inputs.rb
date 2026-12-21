# frozen_string_literal: true

module Ci
  module Catalog
    module OrderedInputs
      # @note jsonb reorders `spec['inputs']` by key length, so the author's order comes from `inputs_order`. Versions
      #   published before that key existed keep the length order until backfilled (https://gitlab.com/gitlab-org/gitlab/-/work_items/619182).
      #   The order is a hint: names that no longer exist are dropped, and unlisted inputs are appended.
      def ordered_inputs
        inputs = spec['inputs']
        return {} unless inputs.is_a?(Hash)

        order = spec['inputs_order']
        return inputs unless order.is_a?(Array)

        inputs.slice(*order, *inputs.keys)
      end
    end
  end
end
