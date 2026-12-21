# frozen_string_literal: true

module Gitlab
  module EventStore
    module Subscriptions
      class NamespacesSubscriptions < BaseSubscriptions
        def register
          cross_root_transfer = ->(event) { event.data[:old_root_namespace_id] != event.data[:new_root_namespace_id] }

          store.subscribe ::Namespaces::UpdateRootStatisticsWorker, to: ::Projects::ProjectDeletedEvent
          store.subscribe ::Namespaces::UpdateRootStatisticsWorker,
            to: ::Groups::GroupTransferedEvent, if: cross_root_transfer
          store.subscribe ::Namespaces::UpdateRootStatisticsWorker,
            to: ::Projects::ProjectTransferedEvent, if: cross_root_transfer
          store.subscribe ::Namespaces::InvalidateDescendantsCacheWorker, to: ::Projects::ProjectArchivedEvent
        end
      end
    end
  end
end
