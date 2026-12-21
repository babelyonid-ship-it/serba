# frozen_string_literal: true

module Mcp
  module Tools
    module Concerns
      module CiPollingHint
        POLL_AFTER_SECONDS = 30
        ACTIVE_STATUSES = (::Ci::HasStatus::ALIVE_STATUSES + %w[scheduled]).freeze

        private

        def add_ci_polling_hint(data)
          data[:poll_after_seconds] = POLL_AFTER_SECONDS if ACTIVE_STATUSES.include?(data[:status])
          data
        end
      end
    end
  end
end
