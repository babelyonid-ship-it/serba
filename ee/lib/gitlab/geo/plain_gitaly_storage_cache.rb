# frozen_string_literal: true

module Gitlab
  module Geo
    # Remembers that a storage answered `RepositoryReplicas` with `Unimplemented`, meaning it is a single
    # Gitaly server rather than Gitaly Cluster, so there are no replicas to compare.
    class PlainGitalyStorageCache
      L1_EXPIRES_IN = 1.minute
      L2_EXPIRES_IN = 24.hours
      # RuntimeError and URI::Error come from an invalid storage configuration.
      CACHE_ERRORS = [RuntimeError, URI::Error, ::Redis::BaseError, ::RedisClient::Error].freeze

      class << self
        include ::Gitlab::Geo::LogHelpers

        def cached?(storage)
          key = cache_key(storage)

          return true if ::Gitlab::Geo.l1_cache.read(key)
          return false unless ::Gitlab::Geo.l2_cache.read(key)

          ::Gitlab::Geo.l1_cache.write(key, true, expires_in: L1_EXPIRES_IN)

          true
        rescue *CACHE_ERRORS => e
          log_cache_failure('Plain Gitaly storage cache lookup failed', storage, e)

          false
        end

        def write(storage)
          key = cache_key(storage)

          ::Gitlab::Geo.l2_cache.write(key, true, expires_in: L2_EXPIRES_IN)
          ::Gitlab::Geo.l1_cache.write(key, true, expires_in: L1_EXPIRES_IN)

          nil
        rescue *CACHE_ERRORS => e
          log_cache_failure('Plain Gitaly storage cache write failed', storage, e)

          nil
        end

        # @note Expires L1 in this process only. Other processes' entries lapse within L1_EXPIRES_IN.
        def expire(storage)
          key = cache_key(storage)

          ::Gitlab::Geo.l1_cache.expire(key)
          ::Gitlab::Geo.l2_cache.expire(key)

          nil
        rescue *CACHE_ERRORS => e
          log_cache_failure('Plain Gitaly storage cache expiry failed', storage, e)

          nil
        end

        private

        def log_cache_failure(message, storage, error)
          log_warning(message, storage: storage, ::Labkit::Fields::ERROR_TYPE => error.class.name)
        end

        def extra_log_data
          { class: name }
        end

        # @note Keyed by the storage's own Gitaly address, so a renamed storage or a new address misses the cache.
        def cache_key(storage)
          address_digest = OpenSSL::Digest::SHA256.hexdigest(::Gitlab::GitalyClient.gitaly_address(storage))

          "replica_comparison_plain_gitaly:#{storage}:#{address_digest}"
        end
      end
    end
  end
end
