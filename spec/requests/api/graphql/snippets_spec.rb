# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'snippets', :with_current_organization, feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:snippets) { create_list(:personal_snippet, 3, :repository, author: current_user) }

  describe 'querying for all fields' do
    before do
      # Mock the expensive blob highlighting operations
      allow(Gitlab::Highlight).to receive(:highlight).and_return('mocked highlighted content')
    end

    let(:query) do
      graphql_query_for(:snippets, { ids: [global_id_of(snippets.first)] }, <<~SELECT)
        nodes { #{all_graphql_fields_for('Snippet')} }
      SELECT
    end

    it 'can successfully query for snippets and their blobs' do
      post_graphql(query, current_user: current_user)

      expect(graphql_data_at(:snippets, :nodes)).to be_one
      expect(graphql_data_at(:snippets, :nodes, :blobs, :nodes)).to be_present
    end
  end

  describe 'granular PAT authorization' do
    let(:user) { current_user }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    context 'with a personal snippet' do
      let(:boundary_object) { :user }
      let(:query) do
        graphql_query_for(:snippets, { ids: [global_id_of(snippets.first)] }, 'nodes { title }')
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', :read_snippet

      it 'returns the snippet to a token that can read the snippets of its user' do
        assignable = ::Authz::PermissionGroups::Assignable.for_permission(:read_snippet).min_by(&:name).name
        token = create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(:user), permissions: [assignable])

        post_graphql(query, token: { personal_access_token: token })

        expect(graphql_data_at(:snippets, :nodes, :title)).to contain_exactly(snippets.first.title)
      end
    end

    context 'with a project snippet' do
      let_it_be(:project) { create(:project, :private, developers: current_user) }
      let_it_be(:project_snippet) do
        create(:project_snippet, :private, :repository, project: project, author: current_user)
      end

      let(:boundary_object) { project }
      let(:snippet_fields) { 'title' }
      let(:query) do
        graphql_query_for(:project, { full_path: project.full_path }, "snippets { nodes { #{snippet_fields} } }")
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_snippet]

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
        let(:parent_data_path) { %i[project] }
        let(:field_data_path) { %i[project snippets] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_snippet] do
        let(:snippet_fields) { 'blobs { nodes { path } }' }
        let(:skipped_data_path) { %i[project snippets nodes blobs nodes path] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_snippet] do
        let(:snippet_fields) { 'blobs { nodes { simpleViewer { type } } }' }
        let(:skipped_data_path) { %i[project snippets nodes blobs nodes simple_viewer type] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_snippet] do
        let(:snippet_fields) { 'blobs { nodes { richViewer { type } } }' }
        let(:skipped_data_path) { %i[project snippets nodes blobs nodes rich_viewer type] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_project, :read_snippet] do
        let(:snippet_fields) { 'userPermissions { readSnippet }' }
        let(:skipped_data_path) { %i[project snippets nodes user_permissions read_snippet] }
      end
    end
  end

  describe 'snippet blob complexity' do
    it 'applies higher complexity to blob content fields' do
      blob_type = Types::Snippets::BlobType

      expect(blob_type.fields['rawPlainData'].complexity).to eq(10)
      expect(blob_type.fields['richData'].complexity).to eq(10)
      expect(blob_type.fields['plainData'].complexity).to eq(10)
    end

    it 'limits more than 8 aliased blob data requests' do
      # create query with 9 aliased rawPlainData fields
      query_string = build_blob_query(%w[a b c d e f g h i].to_h { |key| [key.to_sym, 'rawPlainData'] })
      complexity_score = calculate_query_complexity(query_string)

      expect(complexity_score).to be > GitlabSchema::DEFAULT_MAX_COMPLEXITY
    end

    it 'allows queries within complexity limits' do
      query_string = build_blob_query({ field1: 'rawPlainData', field2: 'name' })
      complexity_score = calculate_query_complexity(query_string)

      expect(complexity_score).to be < GitlabSchema::DEFAULT_MAX_COMPLEXITY
    end

    # Raising a field's complexity is a breaking change, so the cost of `blobs` must not
    # depend on how many paths are requested.
    it 'does not scale blobs complexity with the number of paths' do
      one_path = calculate_query_complexity(paths_blob_query(%w[a]))
      many_paths = calculate_query_complexity(paths_blob_query(Array.new(50) { |i| "f#{i}" }))

      expect(many_paths).to eq(one_path)
    end
  end

  describe 'project snippets complexity' do
    let_it_be(:project) { create(:project, :public) }

    it 'blocks high complexity queries with multiple project aliases' do
      # Build query with multiple project aliases requesting blob data
      query_string = <<~GRAPHQL
        query {
          p1: project(fullPath: "#{project.full_path}") {
            snippets(first: 100) {
              nodes {
                blobs {
                  nodes {
                    rawPlainData
                  }
                }
              }
            }
          }
          p2: project(fullPath: "#{project.full_path}") {
            snippets(first: 100) {
              nodes {
                blobs {
                  nodes {
                    rawPlainData
                  }
                }
              }
            }
          }
        }
      GRAPHQL

      complexity_score = calculate_query_complexity(query_string)
      expect(complexity_score).to be > GitlabSchema::DEFAULT_MAX_COMPLEXITY
    end

    it 'allows single-project snippet queries' do
      query_string = <<~GRAPHQL
        query {
          project(fullPath: "#{project.full_path}") {
            snippets(first: 100) {
              nodes {
                title
                blobs {
                  nodes {
                    rawPlainData
                  }
                }
              }
            }
          }
        }
      GRAPHQL

      complexity_score = calculate_query_complexity(query_string)
      expect(complexity_score).to be < GitlabSchema::DEFAULT_MAX_COMPLEXITY
    end
  end

  describe 'snippet blob data size limit' do
    let_it_be(:snippet) { create(:personal_snippet, :repository, author: current_user) }

    let(:path) { 'CHANGELOG' }
    let(:blob_size) { snippet.blobs([path]).sum(&:size) }

    context 'when a data field is selected' do
      # Budget for exactly one copy of the blob, so a second `blobs` field is the only thing
      # that can tip the request over and the two examples below differ by nothing else.
      before do
        stub_const('Resolvers::Snippets::BlobsResolver::TOTAL_BLOB_DATA_SIZE_LIMIT', blob_size)
      end

      it 'allows a request that stays within the limit', :aggregate_failures do
        post_graphql(aliased_blobs_query(%w[b1]), current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:snippets, :nodes, 0, :b1, :nodes, 0, :rawPlainData)).to be_present
      end

      # Each aliased `blobs` field resolves through its own resolver instance, so a total kept
      # per instance would let this through even though the request loads the blob twice.
      it 'rejects aliased blobs fields whose combined data exceeds the limit' do
        post_graphql(aliased_blobs_query(%w[b1 b2]), current_user: current_user)

        expect(graphql_errors)
          .to include(a_hash_including('message' => a_string_matching(/Max blobs size limit exceeded/)))
      end

      it 'rejects aliased blobs fields that select a data field through edges' do
        post_graphql(aliased_blobs_query(%w[b1 b2], shape: 'edges { node { rawPlainData } }'),
          current_user: current_user)

        expect(graphql_errors)
          .to include(a_hash_including('message' => a_string_matching(/Max blobs size limit exceeded/)))
      end
    end

    context 'when no data field is selected' do
      # Metadata-only queries are never charged, so they have to pass with no budget at all.
      before do
        stub_const('Resolvers::Snippets::BlobsResolver::TOTAL_BLOB_DATA_SIZE_LIMIT', 0)
      end

      it 'allows aliased blobs fields, which only load a short prefix each', :aggregate_failures do
        post_graphql(aliased_blobs_query(%w[b1 b2], selection: 'path size binary'), current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:snippets, :nodes, 0, :b2, :nodes, 0))
          .to include('path' => path, 'size' => blob_size, 'binary' => false)
      end

      # Uses a file well over the prefix, so `binary` really is decided from a truncated blob.
      it 'detects a binary file from the metadata prefix', :aggregate_failures do
        image = 'files/images/6049019_460s.jpg'
        image_blob = snippet.blobs([image]).first

        post_graphql(aliased_blobs_query(%w[b1], path: image, selection: 'path size binary simpleViewer { type }'),
          current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:snippets, :nodes, 0, :b1, :nodes, 0))
          .to include('path' => image, 'size' => image_blob.size, 'binary' => true,
            'simpleViewer' => a_hash_including('type' => 'simple'))
      end
    end

    # Runs against the real limit, which the snippet page has to stay inside. It selects
    # only metadata, so nothing is charged.
    it 'allows the app snippet query, which selects only metadata', :aggregate_failures do
      query = get_graphql_query_as_string('app/graphql/queries/snippet/snippet.query.graphql',
        with_base_path: false)

      post_graphql(query, current_user: current_user, variables: { ids: [global_id_of(snippet)] })

      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:snippets, :nodes, 0, :blobs, :nodes).pluck('path'))
        .to match_array(snippet.list_files)
    end
  end

  private

  def aliased_blobs_query(alias_names, path: self.path, selection: 'rawPlainData', shape: "nodes { #{selection} }")
    fields = alias_names.map do |name|
      %(#{name}: blobs(paths: ["#{path}"]) { #{shape} })
    end

    graphql_query_for(:snippets, { ids: [global_id_of(snippet)] }, <<~SELECT)
      nodes { #{fields.join("\n")} }
    SELECT
  end

  def build_blob_query(field_map)
    field_requests = field_map.map { |alias_name, field| "#{alias_name}: #{field}" }

    <<~GRAPHQL
    query {
      project(fullPath: "test") {
        snippets {
          nodes {
            blobs {
              nodes {
                #{field_requests.join("\n")}
              }
            }
          }
        }
      }
    }
    GRAPHQL
  end

  def paths_blob_query(paths)
    graphql_query_for(:snippets, { ids: [global_id_of(snippets.first)] }, <<~SELECT)
      nodes { blobs(paths: #{paths.to_json}) { nodes { path rawPlainData } } }
    SELECT
  end
end
