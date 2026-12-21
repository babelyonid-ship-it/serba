# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::ListWikiPageVersionsTool, :clean_gitlab_redis_repository_cache,
  feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:project, freeze: false) { create(:project, :public) }
  let_it_be(:wiki_page_meta) { create(:wiki_page_meta, :for_wiki_page, container: project) }

  let(:params) { { slug: wiki_page_meta.canonical_slug, project_id: project.full_path } }

  subject(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  before_all do
    project.add_developer(user)
    group.add_developer(user)
  end

  describe 'versioning' do
    it 'registers version 0.1.0' do
      expect(tool.version).to eq(Mcp::Tools::Concerns::Constants::VERSIONS[:v0_1_0])
    end

    it 'leaves operation_name unset so GraphQL infers the single root field' do
      expect(tool.operation_name).to be_nil
    end
  end

  describe '#build_variables' do
    it 'resolves the project, slug, and default page size', :aggregate_failures do
      variables = tool.build_variables

      expect(variables[:slug]).to eq(wiki_page_meta.canonical_slug)
      expect(variables[:projectId]).to eq(project.to_global_id.to_s)
      expect(variables[:first]).to eq(described_class::DEFAULT_PAGE_SIZE)
      expect(variables).not_to have_key(:namespaceId)
      expect(variables).not_to have_key(:after)
    end

    context 'when first and after are provided' do
      let(:params) { super().merge(first: 5, after: 'CURSOR') }

      it 'forwards pagination variables', :aggregate_failures do
        variables = tool.build_variables

        expect(variables[:first]).to eq(5)
        expect(variables[:after]).to eq('CURSOR')
      end
    end

    context 'when project_id is a numeric ID' do
      let(:params) { super().merge(project_id: project.id.to_s) }

      it 'resolves the numeric ID to the project global ID' do
        expect(tool.build_variables[:projectId]).to eq(project.to_global_id.to_s)
      end
    end

    context 'when group_id is provided' do
      let(:params) { { slug: 'home', group_id: group.full_path } }

      it 'resolves the group', :aggregate_failures do
        variables = tool.build_variables

        expect(variables[:namespaceId]).to eq(group.to_global_id.to_s)
        expect(variables).not_to have_key(:projectId)
      end
    end

    context 'when neither project_id nor group_id is provided' do
      let(:params) { { slug: 'home' } }

      it 'raises an ArgumentError' do
        expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
      end
    end

    context 'when both project_id and group_id are provided' do
      let(:params) { { slug: 'home', project_id: project.full_path, group_id: group.full_path } }

      it 'raises an ArgumentError rather than silently picking one' do
        expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
      end
    end
  end

  describe '#governed_containers' do
    it 'returns the resolved project' do
      expect(tool.governed_containers).to match_array([project, nil])
    end

    context 'when group_id is provided' do
      let(:params) { { slug: 'home', group_id: group.full_path } }

      it 'returns the resolved group' do
        expect(tool.governed_containers).to match_array([nil, group])
      end
    end
  end

  describe '#group_wikis_supported?' do
    it 'is disabled in FOSS' do
      method = described_class.instance_method(:group_wikis_supported?)
      method = method.super_method until method.owner == described_class

      expect(method.bind_call(tool)).to be(false)
    end
  end

  describe '#process_result' do
    def process(result)
      allow(GitlabSchema).to receive(:execute).and_return(result)
      tool.execute
    end

    context 'when versions are returned' do
      let(:result) do
        {
          'data' => {
            'wikiPage' => {
              'versions' => {
                'nodes' => [
                  {
                    'sha' => 'abc123',
                    'authoredDate' => '2026-12-10T12:00:00Z',
                    'authorName' => 'Alice Example',
                    'message' => 'Update page',
                    'author' => { 'username' => 'alice' }
                  },
                  {
                    'sha' => 'def456',
                    'authoredDate' => '2026-12-09T10:00:00Z',
                    'authorName' => 'External Author',
                    'message' => 'Initial import',
                    'author' => nil
                  }
                ],
                'pageInfo' => {
                  'endCursor' => 'Mg',
                  'hasNextPage' => true
                }
              }
            }
          }
        }
      end

      it 'formats version items and pagination metadata, keeping author: nil when unmatched', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(false)
        expect(processed[:structuredContent]).to eq(
          items: [
            {
              'sha' => 'abc123',
              'authored_date' => '2026-12-10T12:00:00Z',
              'author_name' => 'Alice Example',
              'message' => 'Update page',
              'author' => { 'username' => 'alice' }
            },
            {
              'sha' => 'def456',
              'authored_date' => '2026-12-09T10:00:00Z',
              'author_name' => 'External Author',
              'message' => 'Initial import',
              'author' => nil
            }
          ],
          metadata: {
            end_cursor: 'Mg'
          }
        )
        parsed = Gitlab::Json::SafeParser.parse(processed[:content].first[:text])
        expect(parsed).to eq(processed[:structuredContent].deep_stringify_keys)
      end
    end

    context 'when the wiki page is not found' do
      let(:result) { { 'data' => { 'wikiPage' => nil } } }

      it 'returns an actionable not-found message', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(true)
        expect(processed[:content].first[:text]).to include(
          "Wiki page '#{wiki_page_meta.canonical_slug}' not found"
        )
        expect(::Mcp::Tools::Base::Response.error_reason(processed)).to eq(:not_found)
      end
    end

    context 'when versions is nil' do
      let(:result) { { 'data' => { 'wikiPage' => { 'versions' => nil } } } }

      it 'returns a not-found error', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(true)
        expect(::Mcp::Tools::Base::Response.error_reason(processed)).to eq(:not_found)
      end
    end

    context 'when result contains errors' do
      let(:result) { { 'errors' => ['Some error occurred'] } }

      it 'returns error response', :aggregate_failures do
        processed = process(result)

        expect(processed[:isError]).to be(true)
        expect(processed[:content].first[:text]).to eq('Some error occurred')
      end
    end
  end

  describe 'integration' do
    it 'executes the query as the current user with the resolved variables' do
      allow(GitlabSchema).to receive(:execute).and_call_original

      tool.execute

      expect(GitlabSchema).to have_received(:execute).with(
        anything,
        variables: hash_including(
          slug: wiki_page_meta.canonical_slug,
          projectId: project.to_global_id.to_s,
          first: described_class::DEFAULT_PAGE_SIZE
        ),
        context: hash_including(current_user: user)
      )
    end

    context 'when the wiki page has multiple versions from known and unknown commit authors' do
      let(:versioned_project) { create(:project, :private, :wiki_repo, developers: user) }
      let(:other_user) { create(:user, developer_of: versioned_project) }
      let(:wiki) { create(:project_wiki, project: versioned_project, user: user) }
      let(:versioned_meta) do
        page = create(:wiki_page, wiki: wiki, title: 'changelog', content: "v1\n", message: 'create page')
        other_wiki = Wiki.for_container(versioned_project, other_user)
        # rubocop:disable Rails/SaveBang -- WikiPage#update is not an ActiveRecord method
        other_wiki.find_page('changelog').update(content: "v2\n", message: 'second edit')
        # rubocop:enable Rails/SaveBang
        wiki.repository.update_file(
          user,
          page.path,
          "v3\n",
          branch_name: wiki.default_branch,
          message: 'external edit',
          author_name: 'External Contributor',
          author_email: 'external@example.com'
        )

        page.find_or_create_meta
      end

      let(:params) { { slug: versioned_meta.canonical_slug, project_id: versioned_project.full_path } }

      it 'returns versions most recent first with author resolution and author: nil fallback',
        :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(false)
        items = result[:structuredContent][:items]
        expect(items.pluck('message')).to eq(['external edit', 'second edit', 'create page'])
        expect(items[0]).to include(
          'author_name' => 'External Contributor',
          'author' => nil,
          'sha' => be_present,
          'authored_date' => be_present
        )
        expect(items[1]).to include('author' => { 'username' => other_user.username })
        expect(items[2]).to include('author' => { 'username' => user.username })
        expect(result[:structuredContent][:metadata]).to eq(end_cursor: nil)
      end

      it 'paginates forward with first and after', :aggregate_failures do
        first_page = described_class.new(
          current_user: user,
          params: params.merge(first: 2),
          access_token: nil
        ).execute

        expect(first_page[:isError]).to be(false)
        expect(first_page[:structuredContent][:items].pluck('message')).to eq(['external edit', 'second edit'])
        cursor = first_page[:structuredContent][:metadata][:end_cursor]
        expect(cursor).to be_present

        second_page = described_class.new(
          current_user: user,
          params: params.merge(first: 2, after: cursor),
          access_token: nil
        ).execute

        expect(second_page[:isError]).to be(false)
        expect(second_page[:structuredContent][:items].pluck('message')).to eq(['create page'])
        expect(second_page[:structuredContent][:metadata]).to eq(end_cursor: nil)
      end
    end

    context 'when the wiki page slug does not exist' do
      let(:params) { { slug: 'nonexistent-page', project_id: project.full_path } }

      it 'returns NOT_FOUND', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include("Wiki page 'nonexistent-page' not found")
        expect(::Mcp::Tools::Base::Response.error_reason(result)).to eq(:not_found)
      end
    end

    context 'when the user lacks read_wiki permission' do
      let_it_be(:wiki_private_project, freeze: false) { create(:project, :public, :wiki_private) }
      let_it_be(:wiki_private_meta) { create(:wiki_page_meta, :for_wiki_page, container: wiki_private_project) }
      let(:params) { { slug: wiki_private_meta.canonical_slug, project_id: wiki_private_project.full_path } }

      it 'returns NOT_FOUND', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(::Mcp::Tools::Base::Response.error_reason(result)).to eq(:not_found)
      end
    end

    context 'when group wikis are not supported' do
      let(:params) { { slug: 'home', group_id: group.full_path } }

      before do
        allow(tool).to receive(:group_wikis_supported?).and_return(false)
      end

      it 'returns an unavailable message without executing a query', :aggregate_failures do
        expect(GitlabSchema).not_to receive(:execute)

        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to eq(
          'Group wikis are not available on this instance. Use project_id to list versions of a project wiki.'
        )
        expect(::Mcp::Tools::Base::Response.error_reason(result)).to eq(:bad_request)
      end
    end
  end
end
