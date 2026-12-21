# frozen_string_literal: true

module EE
  module Issues
    module LookAheadPreloads
      extend ActiveSupport::Concern
      extend ::Gitlab::Utils::Override

      private

      # @note IssuePolicy calls `epic_work_item?`, which reads each issue's namespace through `work_item_type`.
      override :unconditional_includes
      def unconditional_includes
        super + [:namespace]
      end

      override :preloads
      def preloads
        super.merge(
          {
            epic: [{ epic: [:work_item, { group: :route }] }],
            sla_due_at: [:issuable_sla],
            metric_images: [:metric_images],
            related_vulnerabilities: :related_vulnerabilities,
            status: [:namespace, { current_status: :custom_status }]
          }
        )
      end
    end
  end
end
