# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.group(fullPath).dependencyAggregations', feature_category: :dependency_management do
  include ApiHelpers
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:current_user) { create(:user, admin: true, developer_of: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:component) { create(:sbom_component) }
  let_it_be(:occurrence) { create(:sbom_occurrence, component: component, project: project) }
  let_it_be(:occurrences) { [occurrence] }
  let_it_be(:variables) { { fullPath: group.full_path } }
  let_it_be(:fields) do
    <<~FIELDS
      id
      name
      version
      componentVersion {
        id
        version
      }
      packager
      vulnerabilityCount
      occurrenceCount
      projectCount
      licenses {
        name
        spdxIdentifier
        url
      }
    FIELDS
  end

  let(:query) { pagination_query }
  let(:nodes_path) { %i[group dependencyAggregations nodes] }

  def pagination_query(params = {})
    nodes = query_nodes(:dependencyAggregations, fields, include_pagination_info: true, args: params)
    graphql_query_for(:group, variables, nodes)
  end

  def package_manager_enum(value)
    Types::Sbom::PackageManagerEnum.values.find { |_, custom_value| custom_value.value == value }.first
  end

  before do
    stub_licensed_features(dependency_scanning: true, security_dashboard: true)
  end

  it_behaves_like 'sbom dependency node' do
    let(:licensed_features) { { dependency_scanning: true, security_dashboard: true } }
  end

  it 'returns aggregated dependencies with occurrence count' do
    post_graphql(query, current_user: current_user)

    expect(graphql_data_at(:group, :dependencyAggregations)).not_to be_nil
    expect(graphql_data_at(:group, :dependencyAggregations, :nodes)).to include(
      a_hash_including(
        'name' => component.name,
        'version' => occurrence.version,
        'componentVersion' => {
          'id' => occurrence.component_version.to_gid.to_s,
          'version' => occurrence.component_version.version
        },
        'occurrenceCount' => 1,
        'projectCount' => 1
      )
    )
  end

  it_behaves_like 'when dependencies graphql query sorted paginated'
  it_behaves_like 'when dependencies graphql query sorted by license'
  it_behaves_like 'when dependencies graphql query filtered by package manager' do
    let(:query) { pagination_query({ package_managers: [:BUNDLER] }) }
    let(:expected_packager) { 'BUNDLER' }
  end

  it_behaves_like 'when dependencies graphql query sorted by severity'
  it_behaves_like 'when dependencies graphql query sorted by name'
  it_behaves_like 'when dependencies graphql query sorted by packager'
  it_behaves_like 'when dependencies graphql query filtered by component name'
  it_behaves_like 'when dependencies graphql query filtered by source type'

  describe 'reachability field' do
    let_it_be(:default_context) { create(:security_project_tracked_context, :default, project: project) }
    let_it_be(:feature_context) { create(:security_project_tracked_context, :tracked, project: project) }

    let(:args) { {} }
    let(:reachability_query) do
      graphql_query_for(:group, variables, query_nodes(:dependencyAggregations, 'name reachability', args: args))
    end

    let(:reachability) do
      graphql_data_at(:group, :dependencyAggregations, :nodes)
        .find { |node| node['name'] == component.name }['reachability']
    end

    before do
      stub_feature_flags(vulnerabilities_across_contexts: true)
    end

    context 'when the occurrence has refs' do
      before_all do
        create(:sbom_occurrence_ref, occurrence: occurrence, project: project, tracked_context: default_context,
          reachability: :not_found)
        create(:sbom_occurrence_ref, occurrence: occurrence, project: project, tracked_context: feature_context,
          reachability: :in_use)
      end

      context 'when filtered by a tracked ref' do
        let(:args) { { tracked_ref_ids: [feature_context.to_global_id] } }

        it 'ignores the filter like the rows do and returns the default branch value', :aggregate_failures do
          post_graphql(reachability_query, current_user: current_user)

          expect(graphql_errors).to be_nil
          expect(reachability).to eq('NOT_FOUND')
        end
      end
    end

    context 'when the occurrence has no refs' do
      before do
        Sbom::Occurrence.id_in(occurrence.id).update_all(reachability: Enums::Sbom.reachability_types[:in_use])
      end

      it 'falls back to the occurrence value', :aggregate_failures do
        post_graphql(reachability_query, current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(reachability).to eq('IN_USE')
      end
    end
  end

  describe 'malware field' do
    let_it_be(:project_b) { create(:project, group: group) }

    let(:malware_fields) { 'name malware' }
    let(:malware_query) do
      nodes = query_nodes(:dependencyAggregations, malware_fields)
      graphql_query_for(:group, variables, nodes)
    end

    it 'avoids N+1 database queries', :request_store do
      vuln = create(:vulnerability, :with_finding, project: project)
      create(:sbom_occurrences_vulnerability, occurrence: occurrence, vulnerability: vuln)
      vuln.vulnerability_read.update!(identifier_names: ['CVE-2021-1234'])

      # Warmup to flush one-time initialization queries before recording the control
      post_graphql(malware_query, current_user: current_user)

      control = ActiveRecord::QueryRecorder.new do
        post_graphql(malware_query, current_user: current_user)
      end

      # Add more occurrences across multiple projects to verify no N+1
      3.times do
        extra_occurrence = create(:sbom_occurrence, project: project_b)
        extra_vuln = create(:vulnerability, :with_finding, project: project_b)
        create(:sbom_occurrences_vulnerability, occurrence: extra_occurrence, vulnerability: extra_vuln)
        extra_vuln.vulnerability_read.update!(identifier_names: ['CVE-2021-1234'])
      end

      expect do
        post_graphql(malware_query, current_user: current_user)
      end.not_to exceed_query_limit(control)
    end
  end

  context 'when authenticated with a granular personal access token' do
    let_it_be(:user) { create(:user, developer_of: group) }

    let(:query) do
      graphql_query_for(:group, variables, query_nodes(:dependencyAggregations, 'name componentVersion { version }'))
    end

    let(:boundary_object) { group }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_group read_dependency]

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      %i[read_group read_dependency] do
      let(:skipped_data_path) { %i[group dependency_aggregations nodes name] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      %i[read_group read_dependency] do
      let(:skipped_data_path) { %i[group dependency_aggregations nodes component_version version] }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
      let(:parent_data_path) { %i[group] }
      let(:field_data_path) { %i[group dependency_aggregations] }
    end

    context 'with read_group and read_dependency' do
      let_it_be(:other_project) { create(:project, group: group) }

      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(group),
          permissions: %i[read_group read_dependency].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the dependency aggregations of the group', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:group, :dependency_aggregations, :nodes, :name)).to contain_exactly(component.name)
      end

      it 'avoids N+1 database queries', :request_store do
        post_graphql(query, token: { personal_access_token: pat })

        control = ActiveRecord::QueryRecorder.new do
          post_graphql(query, token: { personal_access_token: pat })
        end

        create_list(:sbom_occurrence, 3, project: other_project)

        expect do
          post_graphql(query, token: { personal_access_token: pat })
        end.not_to exceed_query_limit(control)
      end
    end
  end
end
