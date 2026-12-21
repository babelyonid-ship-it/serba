# frozen_string_literal: true

module Types
  module AuditEvents
    module Instance
      class StreamingDestinationType < ::Types::BaseObject
        graphql_name 'InstanceAuditEventStreamingDestination'
        description 'Represents an external destination to stream instance level audit events.'
        authorize :read_audit_event_streaming_destination
        authorize_granular_token permissions: :read_audit_event_streaming_destination,
          boundary: :instance, boundary_type: :instance, assignable_when: [:admin]

        implements AuditEventStreamingDestinationInterface

        field :namespace_filters, [::Types::AuditEvents::Instance::NamespaceFilterType],
          null: true,
          description: 'List of subgroup or project filters for the destination.'
      end
    end
  end
end
