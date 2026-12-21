# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Security inventory GraphQL queries', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:category) { create(:security_category, namespace: group) }

  before_all do
    group.add_owner(user)
  end

  before do
    stub_licensed_features(security_inventory: true)
  end

  def record_queries
    ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: user) }
  end

  shared_examples 'a query that does not grow with the number of rows' do |ignoring: nil|
    it 'does not execute N+1 queries', :request_store, :aggregate_failures do
      add_row
      post_graphql(query, current_user: user)

      control = record_queries
      expect_graphql_errors_to_be_empty

      2.times { add_row }

      expect { post_graphql(query, current_user: user) }.not_to exceed_all_query_limit(control).ignoring(ignoring)

      expect_graphql_errors_to_be_empty
      expect(graphql_dig_at(graphql_data, *nodes_path).size).to eq(3)
    end
  end

  describe 'subgroups security details' do
    let(:nodes_path) { [:group, :descendant_groups, :nodes] }
    let(:query) do
      graphql_query_for('group', { 'fullPath' => group.full_path }, <<~QUERY)
        descendantGroups(archived: false, includeParentDescendants: false, first: 20) {
          nodes {
            id
            fullPath
            projectsCount
            analyzerStatuses { analyzerType success failure notConfigured stale }
            vulnerabilityNamespaceStatistic { critical high }
          }
        }
      QUERY
    end

    def add_row
      subgroup = create(:group, parent: group)
      create(:project, group: subgroup)
      create(:vulnerability_namespace_statistic, group: subgroup, critical: 1)
      create(:analyzer_namespace_status, group: subgroup, analyzer_type: :sast)
    end

    def project_count_queries(recorder)
      recorder.log.count { |sql| sql.include?('UNNEST') }
    end

    # The total project count of each group is still one query per group.
    it_behaves_like 'a query that does not grow with the number of rows', ignoring: /UNNEST/

    it 'loads the analyzer statuses of all groups in one query', :request_store do
      3.times { add_row }

      expect(record_queries.log.count { |sql| sql.include?('FROM "analyzer_namespace_statuses"') }).to eq(1)
    end

    it 'counts the projects once per group', :request_store do
      3.times { add_row }

      expect(project_count_queries(record_queries)).to eq(3)
    end

    context 'when notConfigured is not selected' do
      let(:query) do
        graphql_query_for('group', { 'fullPath' => group.full_path }, <<~QUERY)
          descendantGroups(archived: false, includeParentDescendants: false, first: 20) {
            nodes { id analyzerStatuses { analyzerType success failure stale } }
          }
        QUERY
      end

      it 'does not count the projects', :request_store do
        3.times { add_row }

        expect(project_count_queries(record_queries)).to eq(0)
      end
    end
  end

  describe 'projects security details' do
    let(:nodes_path) { [:namespace_security_projects, :edges] }
    let(:query) do
      <<~QUERY
        query {
          namespaceSecurityProjects(namespaceId: "#{group.to_gid}", first: 20) {
            edges {
              node {
                id
                fullPath
                containerScanningForRegistryEnabled
                vulnerabilityStatistic { critical high }
                analyzerStatuses { analyzerType status }
              }
            }
          }
        }
      QUERY
    end

    def add_row
      create(:project, group: group).tap do |project|
        create(:security_inventory_filters, project: project)
        create(:vulnerability_statistic, project: project, critical: 1)
        create(:analyzer_project_status, project: project, analyzer_type: :sast)
      end
    end

    it_behaves_like 'a query that does not grow with the number of rows'

    context 'when the security fields are not selected' do
      let(:query) do
        <<~QUERY
          query {
            namespaceSecurityProjects(namespaceId: "#{group.to_gid}", first: 20) {
              edges { node { id fullPath } }
            }
          }
        QUERY
      end

      it 'does not load the security data', :request_store do
        3.times { add_row }

        security_tables = /FROM "(project_security_settings|vulnerability_statistics|analyzer_project_statuses)"/

        expect(record_queries.log.grep(security_tables)).to be_empty
      end
    end
  end
end
