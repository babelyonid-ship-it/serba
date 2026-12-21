# frozen_string_literal: true

module Types
  module AuditEvents
    module Group
      class StreamingDestinationType < ::Types::BaseObject
        graphql_name 'GroupAuditEventStreamingDestination'
        description 'Represents an external destination to stream group level audit events.'
        authorize :read_audit_event_streaming_destination
        authorize_granular_token permissions: :read_audit_event_streaming_destination,
          boundary: :group, boundary_type: :group

        implements AuditEventStreamingDestinationInterface

        field :group, ::Types::GroupType,
          null: false,
          description: 'Group to which the destination belongs.'

        field :namespace_filters, [::Types::AuditEvents::Group::NamespaceFilterType],
          null: true,
          description: 'List of subgroup or project filters for the destination.'
      end
    end
  end
end
