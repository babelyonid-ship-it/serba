# frozen_string_literal: true

module Namespaces
  class UpdateRootStatisticsWorker
    include Gitlab::EventStore::Subscriber

    data_consistency :always

    idempotent!

    feature_category :source_code_management

    def handle_event(event)
      case event
      when ::Groups::GroupTransferedEvent, ::Projects::ProjectTransferedEvent
        namespace_ids = event.data.values_at(:old_root_namespace_id, :new_root_namespace_id)

        Namespace.id_in(namespace_ids).each do |namespace|
          ScheduleAggregationWorker.schedule_for(namespace)
        end
      else
        namespace = Namespace.find_by_id(event.data[:namespace_id])
        return unless namespace

        ScheduleAggregationWorker.schedule_for(namespace)
      end
    end
  end
end
