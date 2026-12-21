# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::ListWikiPageVersionsService, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:project, freeze: false) { create(:project, :public) }
  let_it_be(:wiki_page_meta) { create(:wiki_page_meta, :for_wiki_page, container: project) }

  let_it_be(:arguments) { { slug: wiki_page_meta.canonical_slug, project_id: project.full_path } }

  let(:service) { described_class.new(name: 'list_wiki_page_versions') }
  let(:request) { Grape::Request.new(Rack::MockRequest.env_for('/api/v4/mcp')) }

  before_all do
    project.add_developer(user)
  end

  before do
    service.set_cred(current_user: user)
  end

  describe 'class configuration' do
    it 'inherits from GraphqlService' do
      expect(described_class.superclass).to eq(Mcp::Tools::Base::GraphqlService)
    end

    it 'registers version 0.1.0' do
      expect(described_class.available_versions).to include('0.1.0')
    end

    it 'locks the description' do
      expect(described_class.version_metadata('0.1.0')[:description]).to eq(
        'List the revision history (most recent first) of a wiki page in a GitLab project or ' \
          'group. Identify the container with exactly one of project_id or group_id.'
      )
    end

    it 'sets the expected annotations', :aggregate_failures do
      expect(service.annotations).to eq(
        title: 'List wiki page versions',
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
      )
    end
  end

  describe 'input schema' do
    it 'locks the full input schema for version 0.1.0' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[slug],
        properties: {
          slug: {
            type: 'string',
            description: 'URL slug of the wiki page.'
          },
          project_id: {
            type: 'string',
            description: 'ID or path of the project. Required if group_id is not provided.'
          },
          group_id: {
            type: 'string',
            description: 'ID or path of the group. Required if project_id is not provided.'
          },
          **Mcp::Tools::Concerns::CursorPagination.input_schema_params(
            items: 'wiki page versions',
            cursor_style: :metadata
          )
        }
      })
    end

    it 'rejects unknown arguments' do
      expect(service.input_schema[:additionalProperties]).to be(false)
    end
  end

  describe '#perform_v0_1_0' do
    it 'executes graphql tool with arguments' do
      expect(service).to receive(:execute_graphql_tool).with(arguments)

      service.send(:perform_v0_1_0, arguments)
    end
  end

  describe '#execute' do
    let_it_be(:params) { { arguments: arguments } }

    it 'retrieves versions of the wiki page from the project', :aggregate_failures do
      result = service.execute(request: request, params: params)

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent][:items]).to match([
        a_hash_including(
          'sha' => be_present,
          'authored_date' => be_present,
          'author_name' => be_present,
          'message' => be_present
        )
      ])
    end

    it 'instantiates the tool with the resolved version and arguments' do
      expect(Mcp::Tools::Wikis::ListWikiPageVersionsTool).to receive(:new).with(
        current_user: user,
        params: params[:arguments],
        version: '0.1.0',
        access_token: nil,
        request: request
      ).and_call_original

      service.execute(request: request, params: params)
    end

    context 'when first is above the maximum' do
      let(:params) { { arguments: arguments.merge(first: 101) } }

      it 'rejects the call without running the tool', :aggregate_failures do
        expect(Mcp::Tools::Wikis::ListWikiPageVersionsTool).not_to receive(:new)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Validation error', 'first')
      end
    end

    context 'when slug is missing' do
      let(:params) { { arguments: { project_id: project.full_path } } }

      it 'rejects the call without running the tool', :aggregate_failures do
        expect(Mcp::Tools::Wikis::ListWikiPageVersionsTool).not_to receive(:new)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Validation error', 'slug')
      end
    end

    context 'when current_user is not set' do
      before do
        service.set_cred(current_user: nil)
      end

      it 'returns an error response', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('current_user is not set')
      end
    end

    context 'when avoiding N+1 queries' do
      let_it_be_with_reload(:n_plus_one_project) { create(:project, :public, :wiki_repo, developers: user) }
      let(:n_plus_one_wiki) { create(:project_wiki, project: n_plus_one_project, user: user) }
      let(:n_plus_one_page) do
        create(:wiki_page, wiki: n_plus_one_wiki, title: 'n-plus-one', content: "v1\n", message: 'v1')
      end

      let(:n_plus_one_meta) { n_plus_one_page.find_or_create_meta }
      let(:arguments) { { slug: n_plus_one_meta.canonical_slug, project_id: n_plus_one_project.full_path } }

      before do
        n_plus_one_meta
      end

      it_behaves_like 'an MCP tool that avoids N+1 queries' do
        def create_additional_records
          2.times do |i|
            author = create(:user, developer_of: n_plus_one_project)
            author_wiki = Wiki.for_container(n_plus_one_project, author)
            # rubocop:disable Rails/SaveBang -- WikiPage#update is not an ActiveRecord method
            author_wiki.find_page('n-plus-one').update(content: "v#{i + 2}\n", message: "edit #{i + 2}")
            # rubocop:enable Rails/SaveBang
          end

          n_plus_one_wiki.find_page('n-plus-one').find_or_create_meta
        end
      end
    end
  end

  describe '#governed_containers' do
    it 'governs by the project named with project_id' do
      expect(service.governed_containers(arguments.with_indifferent_access).containers).to contain_exactly(project)
    end
  end
end
