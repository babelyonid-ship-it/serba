# frozen_string_literal: true

module Enums
  module MergeRequests
    module ComplianceViolation
      def self.reasons
        {
          approved_by_merge_request_author: 0,
          approved_by_committer: 1,
          approved_by_insufficient_users: 2
        }.freeze
      end

      def self.severity_levels
        {
          info: 0,
          low: 1,
          medium: 2,
          high: 3,
          critical: 4
        }.freeze
      end
    end
  end
end
