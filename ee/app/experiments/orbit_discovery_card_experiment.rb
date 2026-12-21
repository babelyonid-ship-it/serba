# frozen_string_literal: true

class OrbitDiscoveryCardExperiment < ApplicationExperiment
  def self.context_keys
    %i[namespace]
  end

  control { false }
  candidate { true }

  # @note Splits by top-level group, so the flag can also be set for a single group.
  def flipper_id
    context.namespace.flipper_id
  end
end
