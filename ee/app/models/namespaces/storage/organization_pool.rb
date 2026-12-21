# frozen_string_literal: true

module Namespaces
  module Storage
    # The storage an Organization's top-level groups share when it is billed as a whole, read through any namespace
    # in it.
    class OrganizationPool
      def initialize(namespace)
        @namespace = namespace
      end

      # @note In megabytes. Every top-level group's purchased storage counts toward the pool, so storage a group
      #   bought before it joined keeps counting until it expires. Each group's storage goes through the same expiry
      #   check as outside Organization billing.
      def additional_purchased_storage_size
        ::Gitlab::SafeRequestStore.fetch(store_key('additional_purchased_storage_size')) do
          ::NamespaceLimit.where(namespace_id: root_namespace_ids).preload(:namespace)
            .sum(&:eligible_additional_purchased_storage_size)
        end
      end

      # @note Push, LFS and merge checks in every group read this, and it scans every project in the Organization,
      #   so it is cached for a minute per Organization. The key holds the nominated group and the top-level group
      #   ids, so a new nomination or a group joining or leaving starts a new key. A fresh read refreshes the cache.
      def repository_size_excess(fresh: false)
        key = store_key('repository_size_excess')
        ::Gitlab::SafeRequestStore.delete(key) if fresh

        ::Gitlab::SafeRequestStore.fetch(key) do
          Rails.cache.fetch(repository_size_excess_cache_key, expires_in: 1.minute, force: fresh,
            race_condition_ttl: 10.seconds) do
            # The nominated group's size limit applies to every project in the Organization.
            billing_namespace.repository_size_excess_for(projects)
          end
        end
      end

      private

      attr_reader :namespace

      def billing_namespace
        namespace.organization_billing_namespace
      end

      def root_namespace_ids
        namespace.organization_billing_root_namespace_ids
      end

      def organization_id
        namespace.root_ancestor.organization_id
      end

      def projects
        ::Project.where(namespace_id: ::Group.by_root_id(root_namespace_ids).select(:id))
      end

      def store_key(name)
        "organizations:#{organization_id}:#{name}"
      end

      def repository_size_excess_cache_key
        root_ids_digest = OpenSSL::Digest::SHA256.hexdigest(root_namespace_ids.sort.join(','))

        ['organizations', organization_id, 'namespaces', billing_namespace.id, root_ids_digest,
          'repository_size_excess']
      end
    end
  end
end
