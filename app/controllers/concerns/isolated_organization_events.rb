# frozen_string_literal: true

# Events have three sharding keys, so query scoping never filters them by Organization.
module IsolatedOrganizationEvents
  extend ActiveSupport::Concern

  private

  # @note Drops loaded events whose project, group or personal namespace is outside the isolated Organization.
  #   Offset-paginated feeds filter after load, so `offset` keeps advancing over the same rows as without isolation.
  def events_in_isolated_organization(events)
    organization = ::Gitlab::Organizations::Isolation.isolated_organization
    return events unless organization

    events = events.to_a
    ActiveRecord::Associations::Preloader.new(
      records: events, associations: [:project, :group, :personal_namespace]
    ).call

    events.select do |event|
      (event.project || event.group || event.personal_namespace).organization_id == organization.id
    end
  end

  # @note The infinite scroll client advances its offset by the events loaded before the Organization filter, not
  #   the ones rendered. A later page the filter emptied renders no HTML, as the empty state would land mid-list.
  #   The first page renders the empty state, as it has no list above it.
  def events_pager_json(events, count, first_page:)
    return render json: { html: '', count: count } if events.empty? && count > 0 && !first_page

    pager_json('events/_events', count, events: events)
  end
end
