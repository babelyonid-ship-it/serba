# frozen_string_literal: true

module Ai
  module DapFactory
    # The outcome of the last trigger build of an enabled Software Factory. Kept in the cache like SyncResult:
    # losing it only hides the last outcome until the next build.
    class ReconcileResult
      CACHE_TTL = 30.days

      APPLIED = 'applied'
      PARTIAL = 'partial'
      FAILED = 'failed'
      STATUSES = [APPLIED, PARTIAL, FAILED].freeze
      DEFAULTS = {
        'version' => nil, 'finished_at' => nil, 'retrying' => false, 'reason' => nil, 'failures' => []
      }.freeze

      attr_reader :status, :version, :finished_at, :reason, :failures

      def self.cache_key(factory_consumer)
        "ai:dap_factory:reconcile_result:#{factory_consumer.id}"
      end

      def self.for(factory_consumer)
        attributes = Rails.cache.read(cache_key(factory_consumer))
        return unless attributes.is_a?(Hash) && STATUSES.include?(attributes['status'])

        attributes = DEFAULTS.deep_dup.merge(attributes.slice('status', *DEFAULTS.keys))
        finished_at = attributes['finished_at']
        attributes['finished_at'] = Time.zone.parse(finished_at) if finished_at.is_a?(String)

        new(**attributes.symbolize_keys)
      end

      def self.from_response(result, version:, retrying: false)
        status = if result.success?
                   APPLIED
                 elsif result.reason == :partial
                   PARTIAL
                 else
                   FAILED
                 end

        new(status: status, version: version, retrying: retrying, reason: (result.reason.to_s if status == FAILED),
          failures: result.payload.to_h.dig(:summary, 'failed') || [])
      end

      def initialize(status:, version:, finished_at: Time.current, retrying: false, reason: nil, failures: [])
        raise ArgumentError, "unknown status: #{status.inspect}" unless STATUSES.include?(status)

        @status = status
        @version = version
        @finished_at = finished_at
        @retrying = retrying
        @reason = reason
        @failures = failures
      end

      def retrying?
        @retrying
      end

      def without_retry
        self.class.new(status: status, version: version, finished_at: finished_at, retrying: false, reason: reason,
          failures: failures)
      end

      def save(factory_consumer)
        Rails.cache.write(self.class.cache_key(factory_consumer), to_h, expires_in: CACHE_TTL)
        self
      end

      def to_h
        {
          'status' => status,
          'version' => version,
          'finished_at' => finished_at&.iso8601,
          'retrying' => retrying?,
          'reason' => reason,
          'failures' => failures
        }
      end
    end
  end
end
