# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::ListWikiPagesService, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:project, freeze: false) { create(:project, :public) }
  let_it_be(:wiki_page_meta) { create(:wiki_page_meta, :for_wiki_page, container: project) }

  let_it_be(:arguments) { { project_id: project.full_path } }

  let(:service) { described_class.new(name: 'list_wiki_pages') }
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

    it 'has correct description' do
      expect(service.description).to eq(
        'List the wiki pages of a GitLab project or group. Provide exactly one of project_id or ' \
          'group_id. Returns each page title, slug, and web URL, never page content; use get_wiki_page ' \
          'to read one page. Each call returns one page of results; when end_cursor is present, pass it ' \
          'as after to fetch the next page. To find pages by their content, use search with scope ' \
          'wiki_blobs. Group wikis are available only on tiers that include them.'
      )
    end

    it 'has readOnlyHint annotation' do
      annotations = service.annotations
      expect(annotations[:readOnlyHint]).to be(true)
    end
  end

  describe 'input schema' do
    let_it_be(:schema) { described_class.version_metadata('0.1.0')[:input_schema] }

    it 'matches the full expected contract' do
      expect(schema).to eq(
        {
          type: 'object',
          properties: {
            project_id: {
              type: 'string',
              description: 'ID or path of the project. Required if group_id is not provided.'
            },
            group_id: {
              type: 'string',
              description: 'ID or path of the group. Required if project_id is not provided.'
            },
            first: {
              type: 'integer',
              minimum: 1,
              maximum: 100,
              description: 'Number of wiki pages to return after the cursor (forward pagination). ' \
                'Max 100.'
            },
            after: {
              type: 'string',
              description: 'Cursor for forward pagination of wiki pages. ' \
                'Use metadata.end_cursor from a previous response.'
            }
          }
        }
      )
    end
  end

  describe '#execute' do
    let_it_be(:params) { { arguments: arguments } }

    it_behaves_like 'an MCP tool that avoids N+1 queries' do
      let_it_be(:wiki_project, freeze: false) { create(:project, developers: [user]) }
      let(:arguments) { { project_id: wiki_project.full_path } }

      before_all do
        create(:wiki_page_meta, :for_wiki_page, container: wiki_project)
      end

      def create_additional_records
        create_list(:wiki_page_meta, 2, :for_wiki_page, container: wiki_project)
      end
    end

    context 'with version 0.1.0' do
      it 'executes graphql tool with arguments' do
        expect(service).to receive(:execute_graphql_tool).with(arguments)

        service.execute(params: { arguments: arguments })
      end
    end

    it 'retrieves wiki pages from project', :aggregate_failures do
      result = service.execute(request: request, params: params)

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to be_present
    end

    it 'instantiates tool with correct parameters' do
      expect(Mcp::Tools::Wikis::ListWikiPagesTool).to receive(:new).with(
        current_user: user,
        params: params[:arguments],
        version: '0.1.0',
        access_token: nil,
        request: request
      ).and_call_original

      service.execute(request: request, params: params)
    end

    context 'when current_user is not set' do
      before do
        service.set_cred(current_user: nil)
      end

      it 'returns error response', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('current_user is not set')
      end
    end
  end

  describe '#governed_containers' do
    let_it_be(:group) { create(:group, :public) }

    it 'governs by the project named with project_id' do
      arguments = { project_id: project.full_path }.with_indifferent_access

      expect(service.governed_containers(arguments).containers).to contain_exactly(project)
    end

    it 'governs by the group named with group_id' do
      arguments = { group_id: group.full_path }.with_indifferent_access

      expect(service.governed_containers(arguments).containers).to contain_exactly(group)
    end
  end
end
