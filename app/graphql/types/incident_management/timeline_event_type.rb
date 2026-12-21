# frozen_string_literal: true

module Types
  module IncidentManagement
    class TimelineEventType < BaseObject
      graphql_name 'TimelineEventType'
      description 'Describes an incident management timeline event'

      authorize :read_timeline_event
      authorize_granular_token permissions: :read_timeline_event, boundary: :project, boundary_type: :project

      def self.authorization_scopes
        super + [:ai_workflows]
      end

      field :id,
        Types::GlobalIDType[::IncidentManagement::TimelineEvent],
        null: false,
        description: 'ID of the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]

      field :author,
        Types::UserType,
        null: true,
        description: 'User that created the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]

      field :updated_by_user,
        Types::UserType,
        null: true,
        description: 'User that updated the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]

      field :incident,
        Types::IssueType,
        null: false,
        description: 'Incident of the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]

      field :note,
        GraphQL::Types::String,
        null: true,
        description: 'Text note of the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]

      field :promoted_from_note,
        Types::Notes::NoteType,
        null: true,
        description: 'Note from which the timeline event was created.',
        scopes: [:api, :read_api, :ai_workflows]

      field :editable,
        GraphQL::Types::Boolean,
        null: false,
        description: 'Indicates the timeline event is editable.',
        scopes: [:api, :read_api, :ai_workflows]

      field :action,
        GraphQL::Types::String,
        null: false,
        description: 'Indicates the timeline event icon.',
        scopes: [:api, :read_api, :ai_workflows]

      field :occurred_at,
        Types::TimeType,
        null: false,
        description: 'Timestamp when the event occurred.',
        scopes: [:api, :read_api, :ai_workflows]

      field :timeline_event_tags,
        ::Types::IncidentManagement::TimelineEventTagType.connection_type,
        null: true,
        description: 'Tags for the incident timeline event.',
        extras: [:lookahead],
        scopes: [:api, :read_api, :ai_workflows],
        resolver: Resolvers::IncidentManagement::TimelineEventTagsResolver

      field :created_at,
        Types::TimeType,
        null: false,
        description: 'Timestamp when the event created.',
        scopes: [:api, :read_api, :ai_workflows]

      field :updated_at,
        Types::TimeType,
        null: false,
        description: 'Timestamp when the event updated.',
        scopes: [:api, :read_api, :ai_workflows]

      markdown_field :note_html, null: true, description: 'HTML note of the timeline event.',
        scopes: [:api, :read_api, :ai_workflows]
    end
  end
end
