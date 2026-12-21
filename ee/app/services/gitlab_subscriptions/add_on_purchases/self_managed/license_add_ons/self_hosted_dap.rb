# frozen_string_literal: true

module GitlabSubscriptions
  module AddOnPurchases
    module SelfManaged
      module LicenseAddOns
        class SelfHostedDap < Base
          # @note Marked packs grant agentic features only: https://gitlab.com/gitlab-org/gitlab/-/work_items/644988
          def exclude_classic_duo?
            add_ons_info.any? && add_ons_info.all?(&:exclude_classic_duo?)
          end

          private

          override :name
          def name
            :self_hosted_dap
          end
        end
      end
    end
  end
end
