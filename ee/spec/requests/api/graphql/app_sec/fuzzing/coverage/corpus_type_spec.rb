# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).corpuses', feature_category: :fuzz_testing do
  include GraphqlHelpers
  include StubRequests

  let_it_be(:corpus) { create(:corpus) }
  let_it_be(:project) { corpus.project }
  let_it_be(:user) { create(:user) }

  let_it_be(:query) do
    %(
      query {
        project(fullPath: "#{project.full_path}") {
          corpuses {
            nodes {
              id
              package {
                id
              }
            }
          }
        }
      }
    )
  end

  before_all do
    project.add_developer(user)
  end

  context 'when the user can read corpus for the project' do
    before do
      stub_licensed_features(coverage_fuzzing: true)
    end

    it 'returns corpus and package' do
      post_graphql(query, current_user: user)

      expect(response).to have_gitlab_http_status(:ok)

      nodes = graphql_data.dig('project', 'corpuses', 'nodes')
      expect(nodes).to contain_exactly({
        'id' => corpus.to_global_id.to_s, 'package' => { 'id' => corpus.package.to_global_id.to_s }
      })
    end
  end

  context 'when the user cannot read corpus for the project' do
    before do
      stub_licensed_features(coverage_fuzzing: false)
    end

    it 'returns nil' do
      post_graphql(query, current_user: user)

      expect(response).to have_gitlab_http_status(:ok)

      nodes = graphql_data.dig('project', 'corpuses', 'nodes')
      expect(nodes).to be_empty
    end
  end

  context 'when authenticated with a granular personal access token' do
    let(:corpus_query) do
      graphql_query_for(:project, { full_path: project.full_path }, query_nodes(:corpuses, 'id'))
    end

    let(:boundary_object) { project }
    let(:request) { post_graphql(corpus_query, token: { personal_access_token: pat }) }

    before do
      stub_licensed_features(coverage_fuzzing: true)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:read_project, :read_coverage_fuzzing_corpus]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project corpuses] }
    end

    context 'with read_project and read_coverage_fuzzing_corpus' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_coverage_fuzzing_corpus].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the corpus', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :corpuses, :nodes, :id)).to contain_exactly(corpus.to_global_id.to_s)
      end

      context 'when the query asks for the package of the corpus' do
        let(:corpus_query) do
          graphql_query_for(:project, { full_path: project.full_path }, query_nodes(:corpuses, 'id package { id }'))
        end

        it 'does not return the corpus without a permission for its package', :aggregate_failures do
          request

          expect(graphql_data_at(:project, :corpuses, :nodes)).to eq([nil])
          expect(graphql_errors).to contain_exactly(a_hash_including(
            'message' => 'Cannot return null for non-nullable field CoverageFuzzingCorpus.package',
            'path' => ['project', 'corpuses', 'nodes', 0, 'package']
          ))
        end
      end
    end
  end
end
