# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'group data transfers', feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project_1) { create(:project, group: group) }
  let_it_be(:project_2) { create(:project, group: group) }

  let(:fields) do
    <<~QUERY
    #{all_graphql_fields_for('GroupDataTransfer'.classify)}
    QUERY
  end

  let(:query) do
    graphql_query_for(
      'group',
      { fullPath: group.full_path },
      query_graphql_field('DataTransfer', params, fields)
    )
  end

  let(:from) { Date.new(2022, 1, 1) }
  let(:to) { Date.new(2023, 1, 1) }
  let(:params) { { from: from, to: to } }
  let(:egress_data) do
    graphql_data.dig('group', 'dataTransfer', 'egressNodes', 'nodes')
  end

  before do
    create(:project_data_transfer, project: project_1, date: '2022-01-01', repository_egress: 1)
    create(:project_data_transfer, project: project_1, date: '2022-02-01', repository_egress: 2)
    create(:project_data_transfer, project: project_2, date: '2022-02-01', repository_egress: 4)
  end

  subject { post_graphql(query, current_user: current_user) }

  context 'with anonymous access' do
    let_it_be(:current_user) { nil }

    before do
      subject
    end

    it_behaves_like 'a working graphql query'

    it 'returns no data' do
      expect(graphql_data_at(:group, :data_transfer)).to be_nil
      expect(graphql_errors).to be_nil
    end
  end

  context 'with authorized user but without enough permissions' do
    before_all do
      group.add_developer(current_user)
    end

    before do
      subject
    end

    it_behaves_like 'a working graphql query'

    it 'returns empty results' do
      expect(graphql_data_at(:group, :data_transfer)).to be_nil
      expect(graphql_errors).to be_nil
    end
  end

  context 'when user has enough permissions' do
    before_all do
      group.add_owner(current_user)
    end

    before do
      subject
    end

    it 'returns real results' do
      expect(response).to have_gitlab_http_status(:ok)

      expect(egress_data.count).to eq(2)

      expect(egress_data.first.keys).to match_array(
        %w[date totalEgress repositoryEgress artifactsEgress packagesEgress registryEgress]
      )

      expect(egress_data.pluck('repositoryEgress')).to match_array(%w[1 6])
    end

    it_behaves_like 'a working graphql query'
  end

  describe 'fine-grained token permissions' do
    let(:user) { current_user }
    let(:boundary_object) { group }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    before_all do
      group.add_owner(current_user)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_group, :read_usage_quotas] do
      let(:skipped_data_path) { [:group, :data_transfer, :egress_nodes, :nodes, 0, :repository_egress] }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
      let(:parent_data_path) { [:group] }
      let(:field_data_path) { [:group, :data_transfer] }
    end
  end
end
