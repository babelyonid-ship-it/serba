# frozen_string_literal: true

module WorkItems
  class ResourceLabelEventsFinder
    def initialize(work_item, params = {})
      @work_item = work_item
      @params = params
    end

    # rubocop: disable CodeReuse/ActiveRecord -- query owned by this finder
    def execute
      relation = params[:id] ? events.id_in(params[:id]) : materialized(events)

      relation.inc_relations.preload(:issue).order(ResourceLabelEvent.arel_table[:id].asc)
    end
    # rubocop: enable CodeReuse/ActiveRecord

    private

    attr_reader :work_item, :params

    def events
      ResourceLabelEvent.by_issue(work_item)
    end

    def materialized(relation)
      Gitlab::SQL::CTE.new(:resource_label_events, relation, materialized: true)
        .apply_to(ResourceLabelEvent.all)
    end
  end
end

WorkItems::ResourceLabelEventsFinder.prepend_mod
