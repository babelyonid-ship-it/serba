# frozen_string_literal: true

module Security
  module DependencyFirewall
    # Redis-backed store for the verdict of a restored-cache package set, keyed by project and the
    # set itself. Pass a user only when a policy bypasses them, which makes the verdict theirs alone;
    # without one, every other user of the project shares the entry.
    class CachedPackagesVerdictCache
      TTL = 2.days
      OUTCOMES = %w[blocked warned allowed].freeze
      FINDING_FIELDS = %w[ecosystem name version outcome reason].freeze

      Entry = Struct.new(:policy_fingerprint, :data_version, :verdict, keyword_init: true)

      def initialize(project:, packages:, user: nil)
        @project_id = project.id
        # Sorted so the same set hashes the same whatever order the job listed it in. JSON, not a
        # joined string, so a name containing a separator can't collide with a different set.
        digest = OpenSSL::Digest::SHA256.hexdigest(
          ::Gitlab::Json.dump(packages.map { |pkg| pkg.values_at(:ecosystem, :name, :version) }.sort)
        )
        # Bump the version whenever a release changes how a package is evaluated without changing a policy or a
        # checkpoint, such as a fix to how a rule matches. Stored verdicts sit outside `cache:gitlab`, so
        # `rake cache:clear` leaves them and they would otherwise live out their TTL. Old keys then expire on it.
        @key = "dependency_firewall:cached_packages_verdict:v2:#{project.id}:#{user ? user.id : 'shared'}:#{digest}"
      end

      # @note Returns nil on a miss, an unreadable entry or a Redis failure.
      def read
        value = with_redis { |redis| redis.get(@key) }

        decode(value) if value
      rescue TypeError, JSON::ParserError => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: @project_id)
        nil
      end

      def write(entry)
        with_redis { |redis| redis.set(@key, ::Gitlab::Json.dump(entry.to_h), ex: TTL.to_i) }

        nil
      end

      private

      def with_redis
        ::Gitlab::Redis::Cache.with { |redis| yield redis }
      rescue ::Redis::BaseError, ::RedisClient::Error, ::ConnectionPool::TimeoutError => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: @project_id)
        nil
      end

      def decode(value)
        data = ::Gitlab::Json::SafeParser.parse(value)
        raise TypeError, 'unexpected verdict entry shape' unless valid_shape?(data)

        verdict = data['verdict']
        Entry.new(
          policy_fingerprint: data['policy_fingerprint'],
          data_version: data['data_version'],
          verdict: {
            outcome: verdict['outcome'].to_sym,
            evaluated: verdict['evaluated'],
            findings: verdict['findings'].map do |finding|
              finding.symbolize_keys.merge(outcome: finding['outcome'].to_sym)
            end
          }
        )
      end

      def valid_shape?(data)
        return false unless data.is_a?(Hash) && data['policy_fingerprint'].is_a?(String) &&
          data['data_version'].is_a?(Array) && data['verdict'].is_a?(Hash)

        verdict = data['verdict']
        OUTCOMES.include?(verdict['outcome']) && verdict['evaluated'].is_a?(Integer) &&
          verdict['findings'].is_a?(Array) && verdict['findings'].all? { |finding| valid_finding?(finding) }
      end

      def valid_finding?(finding)
        finding.is_a?(Hash) && finding.keys.sort == FINDING_FIELDS.sort && OUTCOMES.include?(finding['outcome'])
      end
    end
  end
end
