# frozen_string_literal: true

module Namespaces
  module Storage
    module NamespaceLimit
      class EmailNotificationService
        include ::Gitlab::ExclusiveLeaseHelpers

        def self.execute(namespace)
          new.execute(namespace)
        end

        def execute(namespace)
          return unless namespace.root_storage_statistics
          return unless ::Namespaces::Storage::NamespaceLimit::Enforcement.enforce_limit?(namespace)

          billing_namespace = namespace.organization_billing_namespace
          return notify_organization(namespace, billing_namespace) if shared_level?(namespace, billing_namespace)

          notify(namespace, namespace, namespace.root_storage_statistics)
        end

        private

        # @note A nominated group that has moved to another Organization keeps the billing link, but its own refresh
        #   writes its own level to its statistics row. Sharing that row would reset the pool's level, so each group
        #   keeps its own level until the link moves too.
        def shared_level?(namespace, billing_namespace)
          billing_namespace.present? && billing_namespace.organization_id == namespace.root_ancestor.organization_id
        end

        # @note Every top-level group reads the Organization's pooled usage, so the nominated group holds the
        #   notification level and is the group the email names. The lease stops two groups' refreshes from
        #   both sending, and the one that waited out the lease re-reads the level the other one stored.
        def notify_organization(namespace, billing_namespace)
          in_lock("namespace_limit_email:organizations:#{namespace.root_ancestor.organization_id}",
            ttl: 1.minute, retries: 20, sleep_sec: 0.05.seconds) do
            notify(namespace, billing_namespace, billing_statistics(billing_namespace))
          end
        rescue ::Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError
          # Another group's refresh is notifying the Organization, and the next refresh checks again.
          nil
        end

        # @note A nominated group without projects has no statistics row until a refresh makes one. Read inside the
        #   lease, so it holds the level the last notification stored.
        def billing_statistics(billing_namespace)
          billing_namespace.reload_root_storage_statistics || billing_namespace.create_root_storage_statistics!
        rescue ActiveRecord::RecordNotUnique
          # A refresh created the row at the same time.
          billing_namespace.reload_root_storage_statistics
        end

        def notify(namespace, notified_namespace, statistics)
          root_storage_size = namespace.root_storage_size
          level = notification_level(root_storage_size)

          return if level == statistics.notification_level.to_sym

          send_notification(level, namespace, notified_namespace, root_storage_size)
          statistics.update!(notification_level: level)
        end

        # @note Under Organization billing the Organization's owners are told, as for the repository limit emails.
        def recipients(namespace)
          billing_namespace = namespace.organization_billing_namespace
          return owners_emails(namespace) unless billing_namespace

          ::GitlabSubscriptions::OrganizationBilling.notification_emails(namespace.organization, billing_namespace)
            .presence || owners_emails(namespace)
        end

        def notification_level(root_storage_size)
          case root_storage_size.usage_ratio
          when 0...0.7 then :storage_remaining
          when 0.7...0.85 then :caution
          when 0.85...0.95 then :warning
          when 0.95...1 then :danger
          when 1..Float::INFINITY then :exceeded
          end
        end

        def owners_emails(namespace)
          if namespace.is_a?(::Group)
            namespace.pluck_member_user(:email, filters: { access_level: GroupMember::OWNER })
          else
            namespace.owners.map(&:email)
          end
        end

        # @note The recipients come from the top-level group whose refresh crossed the threshold, as the pool is
        #   built from its Organization. The email names notified_namespace.
        def send_notification(level, namespace, notified_namespace, root_storage_size)
          return if level == :storage_remaining

          owner_emails = recipients(namespace)
          usage_values = {
            current_size: root_storage_size.current_size,
            limit: root_storage_size.limit,
            usage_ratio: root_storage_size.usage_ratio
          }

          if level == :exceeded
            NamespaceLimitMailer.notify_out_of_storage(
              namespace: notified_namespace,
              recipients: owner_emails,
              usage_values: usage_values).deliver_later
          else
            NamespaceLimitMailer.notify_limit_warning(
              namespace: notified_namespace,
              recipients: owner_emails,
              usage_values: usage_values).deliver_later
          end
        end
      end
    end
  end
end
