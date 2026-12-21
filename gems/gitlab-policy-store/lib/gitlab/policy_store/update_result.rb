# frozen_string_literal: true

module Gitlab
  module PolicyStore
    # What `update` returns: the policy as stored after the call, and the supplied
    # attributes whose stored value this call changed.
    UpdateResult = Data.define(:policy, :changed_attribute_names) do
      def initialize(policy:, changed_attribute_names:)
        super(policy: policy, changed_attribute_names: changed_attribute_names.dup.freeze)
      end
    end
  end
end
