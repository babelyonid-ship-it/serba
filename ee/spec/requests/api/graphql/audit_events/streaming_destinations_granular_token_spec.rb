# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Audit event streaming destinations with a granular personal access token',
  feature_category: :audit_events do
  include GraphqlHelpers

  let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

  before do
    stub_licensed_features(external_audit_events: true)
  end

  describe 'Group.externalAuditEventStreamingDestinations' do
    let_it_be(:user) { create(:user) }
    let_it_be(:group) { create(:group, owners: user) }
    let_it_be(:destination) { create(:audit_events_group_external_streaming_destination, group: group) }
    let_it_be(:filter) do
      create(:audit_events_streaming_group_namespace_filters, external_streaming_destination: destination)
    end

    let(:boundary_object) { group }
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group externalAuditEventStreamingDestinations] }
    let(:query) do
      graphql_query_for(:group, { full_path: group.full_path },
        query_nodes(:external_audit_event_streaming_destinations, 'id namespaceFilters { id }'))
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_group read_audit_event_streaming_destination]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group

    context 'when the token holds read_audit_event_streaming_destination' do
      let(:pat) do
        permissions = %i[read_group read_audit_event_streaming_destination].map do |permission|
          ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
        end

        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(group), permissions: permissions)
      end

      it 'returns the destination and its namespace filter', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:group, :external_audit_event_streaming_destinations, :nodes, :namespace_filters))
          .to contain_exactly({ 'id' => filter.to_global_id.to_s })
      end
    end
  end

  describe 'Query.auditEventsInstanceStreamingDestinations' do
    let_it_be(:user) { create(:user, :admin) }
    let_it_be(:filter) { create(:audit_events_streaming_instance_namespace_filters) }

    let(:boundary_object) { :instance }
    let(:query) do
      graphql_query_for(:audit_events_instance_streaming_destinations, {}, 'nodes { id namespaceFilters { id } }')
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_audit_event_streaming_destination

    context 'when the token holds read_audit_event_streaming_destination' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(:instance),
          permissions: [::Authz::PermissionGroups::Assignable.preferred_for_permission(
            :read_audit_event_streaming_destination).name])
      end

      it 'returns the destination and its namespace filter', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:audit_events_instance_streaming_destinations, :nodes, :namespace_filters))
          .to contain_exactly({ 'id' => filter.to_global_id.to_s })
      end
    end
  end
end
