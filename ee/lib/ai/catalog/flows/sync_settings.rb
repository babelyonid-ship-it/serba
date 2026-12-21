# frozen_string_literal: true

module Ai
  module Catalog
    module Flows
      # Decides whether a change to a group's settings can add or remove foundational flows in its projects.
      module SyncSettings
        # A group's lock decides its descendants' values, so changing it also needs a sync.
        SETTINGS = SystemProvisioningAuthorization::PROJECT_ELIGIBILITY_SETTINGS
          .flat_map { |setting| [setting, "lock_#{setting}"] }
          .freeze
        private_constant :SETTINGS

        def self.sync_needed?(setting_names, flow_refs)
          !flow_refs.nil? || setting_names.map(&:to_s).intersect?(SETTINGS)
        end
      end
    end
  end
end
