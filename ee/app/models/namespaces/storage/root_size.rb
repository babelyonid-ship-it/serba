# frozen_string_literal: true

module Namespaces
  module Storage
    class RootSize
      CURRENT_SIZE_CACHE_KEY = 'root_storage_current_size'
      EXPIRATION_TIME = 10.minutes
      LIMIT_CACHE_NAME = 'root_storage_size_limit'
      DASHBOARD_LIMIT_CACHE_NAME = 'root_dashboard_size_limit'

      def initialize(root_namespace)
        @root_namespace = root_namespace.root_ancestor # just in case the true root isn't passed
      end

      def above_size_limit?
        return false unless valid_enforcement?
        return false unless usage_ratio > 1

        update_first_enforcement_timestamp
        update_last_enforcement_timestamp

        true
      end

      def usage_ratio
        return 0 if limit == 0

        current_size.to_f / limit
      end

      def current_size
        @current_size ||= Rails.cache.fetch(current_size_cache_key, expires_in: EXPIRATION_TIME) do
          if organization_billing_namespace
            pooled_root_storage_statistics.sum(&:cost_factored_storage_size)
          else
            root_storage_statistics&.cost_factored_storage_size || 0
          end
        end
      end

      def limit
        # https://docs.gitlab.com/ee/user/storage_usage_quotas#namespace-storage-limit
        @limit ||= Rails.cache.fetch(limit_cache_key, expires_in: EXPIRATION_TIME) do
          enforceable_storage_limit.megabytes +
            purchased_storage_size.megabytes
        end
      end

      def dashboard_limit
        @dashboard_limit ||= Rails.cache.fetch(dashboard_limit_cache_key, expires_in: EXPIRATION_TIME) do
          limits_namespace.actual_limits.storage_size_limit.megabytes +
            purchased_storage_size.megabytes
        end
      end

      def remaining_storage_size
        [limit - current_size, 0].max
      end

      def valid_enforcement?
        enforce_limit?
      end

      def enforce_limit?
        ::Namespaces::Storage::NamespaceLimit::Enforcement.enforce_limit?(root_namespace)
      end

      alias_method :enabled?, :enforce_limit?

      def error_message
        message_params = { namespace_name: root_namespace.name }

        @error_message_object ||=
          ::EE::Gitlab::NamespaceStorageSizeErrorMessage.new(checker: self, message_params: message_params)
      end

      def exceeded_size(change_size = 0)
        size = current_size + change_size - limit

        [size, 0].max
      end

      def changes_will_exceed_size_limit?(change_size, project)
        change_size *= ::Namespaces::Storage::CostFactor.cost_factor_for(project)

        limit != 0 && exceeded_size(change_size) > 0
      end

      def enforcement_type
        :namespace_storage_limit
      end

      private

      attr_reader :root_namespace

      delegate :root_storage_statistics, :organization_billing_namespace, :organization_billing_root_namespace_ids,
        to: :root_namespace

      # @note The Organization's nominated group when the Organization is billed as a whole.
      def limits_namespace
        organization_billing_namespace || root_namespace
      end

      # @note In megabytes, pooled across the Organization's top-level groups when it is billed as a whole.
      def purchased_storage_size
        root_namespace.actual_additional_purchased_storage_size
      end

      def pooled_root_storage_statistics
        ::Namespace::RootStorageStatistics
          .for_namespace_ids(organization_billing_root_namespace_ids)
          .with_namespace_associations
      end

      def current_size_cache_key
        return pooled_current_size_cache_key if organization_billing_namespace

        [
          root_storage_statistics&.cache_key_with_version,
          'namespaces',
          root_namespace.id,
          CURRENT_SIZE_CACHE_KEY
        ].compact
      end

      # @note Any member group's statistics refresh bumps updated_at, which changes the key.
      def pooled_current_size_cache_key
        ids = organization_billing_root_namespace_ids
        store_key = "organizations:#{root_namespace.organization_id}:root_storage_statistics_updated_at"
        latest_update = ::Gitlab::SafeRequestStore.fetch(store_key) do
          ::Namespace::RootStorageStatistics.for_namespace_ids(ids).maximum(:updated_at)
        end

        [
          'organizations', root_namespace.organization_id,
          'namespaces', organization_billing_namespace.id,
          root_namespace_ids_digest,
          latest_update&.utc&.to_fs(:usec),
          CURRENT_SIZE_CACHE_KEY
        ].compact
      end

      def limit_cache_key
        [
          limits_namespace.actual_limits.cache_key_with_version,
          'namespaces',
          limits_namespace.id,
          *pool_cache_key_parts,
          limit_cache_name
        ]
      end

      def dashboard_limit_cache_key
        [
          limits_namespace.actual_limits.cache_key_with_version,
          'namespaces',
          limits_namespace.id,
          *pool_cache_key_parts,
          DASHBOARD_LIMIT_CACHE_NAME
        ]
      end

      # @note The pooled limits include every top-level group's purchased storage, so they are cached apart from the
      #   nominated group's own. Turning the flag off then reads the own limit at once, and a group joining or
      #   leaving the Organization starts a new key.
      def pool_cache_key_parts
        return [] unless organization_billing_namespace

        ['pool', root_namespace_ids_digest]
      end

      def root_namespace_ids_digest
        OpenSSL::Digest::SHA256.hexdigest(organization_billing_root_namespace_ids.sort.join(','))
      end

      def enforceable_storage_limit
        ::Namespaces::Storage::NamespaceLimit::Enforcement.enforceable_storage_limit(limits_namespace)
      end

      def limit_cache_name
        LIMIT_CACHE_NAME
      end

      def update_first_enforcement_timestamp
        Rails.cache.fetch(['namespaces', root_namespace.id, 'first_enforcement_tracking'], expires_in: 7.days) do
          namespace_limit = root_namespace.namespace_limit

          next if namespace_limit.first_enforced_at.present?

          Gitlab::Database::QueryAnalyzers::PreventWritesOnGet.allow_write_on_get(
            url: 'https://gitlab.com/gitlab-org/gitlab/-/issues/608670') do
            namespace_limit.update(first_enforced_at: Time.current)
          end
        end
      end

      def update_last_enforcement_timestamp
        Rails.cache.fetch(['namespaces', root_namespace.id, 'last_enforcement_tracking'], expires_in: 1.day) do
          namespace_limit = root_namespace.namespace_limit

          Gitlab::Database::QueryAnalyzers::PreventWritesOnGet.allow_write_on_get(
            url: 'https://gitlab.com/gitlab-org/gitlab/-/issues/608670') do
            namespace_limit.update(last_enforced_at: Time.current)
          end
        end
      end
    end
  end
end
