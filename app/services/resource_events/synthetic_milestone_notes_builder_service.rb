# frozen_string_literal: true

# We store events about resource milestone changes in a separate table,
# but we still want to display notes about milestone changes
# as classic system notes in UI. This service generates "synthetic" notes for
# milestone event changes.

module ResourceEvents
  class SyntheticMilestoneNotesBuilderService < BaseSyntheticNotesBuilderService
    private

    def synthetic_notes
      milestone_change_events.filter_map do |event|
        next unless readable_milestone?(event.milestone)

        MilestoneNote.from_event(event, resource: resource, resource_parent: resource_parent)
      end
    end

    def milestone_change_events
      return [] unless resource.respond_to?(:resource_milestone_events)

      events = resource.resource_milestone_events.includes(milestone: [:project, :group], user: :status) # rubocop: disable CodeReuse/ActiveRecord -- preloads used by readable_milestone? and MilestoneNote
      apply_common_filters(events)
    end

    # @note Events can point at a milestone from a group the issuable has since moved out of.
    #   Same check as ResourceMilestoneEventFinder: one read_milestone check per milestone parent.
    def readable_milestone?(milestone)
      return true unless milestone

      parent = milestone.resource_parent
      readable_milestone_parents.fetch([parent.class.name, parent.id]) do |key|
        readable_milestone_parents[key] = Ability.allowed?(current_user, :read_milestone, parent)
      end
    end

    def readable_milestone_parents
      @readable_milestone_parents ||= {}
    end

    def table_name
      'resource_milestone_events'
    end
  end
end
