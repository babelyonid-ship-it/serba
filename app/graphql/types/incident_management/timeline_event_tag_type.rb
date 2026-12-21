# frozen_string_literal: true

module Types
  module IncidentManagement
    class TimelineEventTagType < BaseObject
      graphql_name 'TimelineEventTagType'

      description 'Describes a tag on an incident management timeline event.'

      authorize :read_timeline_event_tag
      authorize_granular_token permissions: :read_timeline_event_tag, boundary: :project, boundary_type: :project

      def self.authorization_scopes
        super + [:ai_workflows]
      end

      field :id,
        Types::GlobalIDType[::IncidentManagement::TimelineEventTag],
        null: false,
        description: 'ID of the timeline event tag.',
        scopes: [:api, :read_api, :ai_workflows]

      field :name,
        GraphQL::Types::String,
        null: false,
        description: 'Name of the timeline event tag.',
        scopes: [:api, :read_api, :ai_workflows]
    end
  end
end
