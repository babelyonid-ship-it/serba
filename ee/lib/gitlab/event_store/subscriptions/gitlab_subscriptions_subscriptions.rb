# frozen_string_literal: true

module Gitlab
  module EventStore
    module Subscriptions
      class GitlabSubscriptionsSubscriptions < BaseSubscriptions
        def register
          store.subscribe ::GitlabSubscriptions::MemberManagement::ApplyPendingMemberApprovalsWorker,
            to: ::Members::MembershipModifiedByAdminCloudEvent,
            if: ->(_) {
              ::Gitlab::CurrentSettings.enable_member_promotion_management?
            }
          store.subscribe ::GitlabSubscriptions::Members::RecordLastActivityWorker,
            to: ::Users::ActivityEvent,
            if: ->(event) {
              return unless ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
              # ActivityService only tracks group members, so these jobs would do nothing.
              return if skip_user_namespace_activity?(event)

              namespace_id = event.data[:namespace_id]

              !GitlabSubscriptions::Members::ActivityService.lease_taken?(
                namespace_id, event.data[:user_id]
              )
            }
          [::Organizations::GroupTransferredEvent, ::Organizations::GroupTransferredCloudEvent].each do |event_class|
            store.subscribe ::Ci::Minutes::ProcessOrganizationTransferEventWorker,
              to: event_class,
              if: ->(event) { ::Ci::Minutes::ProcessOrganizationTransferEventWorker.dispatch?(event) }
          end
        end

        private

        def skip_user_namespace_activity?(event)
          return false unless event.data[:namespace_type] == ::Namespaces::UserNamespace.sti_name

          Feature.enabled?(:skip_record_last_activity_for_user_namespaces,
            ::Namespaces::UserNamespace.actor_from_id(event.data[:namespace_id]))
        end
      end
    end
  end
end
