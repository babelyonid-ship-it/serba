# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Search::SearchService, feature_category: :mcp_server do
  let(:mock_tool_global) do
    instance_double(Mcp::Tools::Base::ApiTool, name: :gitlab_search_in_instance, settings: {})
  end

  let(:mock_tool_group) do
    instance_double(Mcp::Tools::Base::ApiTool, name: :gitlab_search_in_group, settings: { resource_name: 'group' })
  end

  let(:mock_tool_project) do
    instance_double(Mcp::Tools::Base::ApiTool, name: :gitlab_search_in_project, settings: { resource_name: 'project' })
  end

  let(:tools) { [mock_tool_global, mock_tool_group, mock_tool_project] }
  let(:service) { described_class.new(tools: tools) }

  describe '.tool_name' do
    it 'returns the correct tool name' do
      expect(described_class.tool_name).to eq('search')
    end
  end

  describe '.tool_aliases' do
    it 'returns deprecated tool names' do
      expect(described_class.tool_aliases).to eq(['gitlab_search'])
    end
  end

  describe '#description' do
    it 'returns the correct description' do
      expect(service.description).to eq("" \
        "Search across GitLab with automatic selection of the best available search method.\n" \
        "Requires `scope` and `search` (for example, `{\"scope\": \"work_items\", \"search\": \"rate limit\"}`).\n" \
        "Set `scope` to the type of content to find (for example, `blobs` for code, `work_items`, " \
        "`merge_requests`, `commits`, `notes`, `projects`); see the `scope` parameter for the " \
        "scopes available at each level. Keyword search matches exact terms. To list work items by " \
        "author, labels, or milestone without a search term, use list_work_items instead.\n\n" \
        "**Capabilities:** basic (keywords, file filters)\n\n" \
        "**Syntax Examples:**\n- Basic: \"bug fix\", \"filename:*.rb\", \"extension:js\"")
    end
  end

  describe '#input_schema' do
    it 'locks the full input schema for version 0.1.0', unless: Gitlab.ee? do
      expect(service.input_schema).to eq({
        type: 'object',
        properties: {
          scope: {
            type: 'string',
            enum: %w[projects groups work_items merge_requests milestones users snippet_titles
              blobs wiki_blobs commits notes],
            description: 'Specify the type of content to search for. Available content types vary by search ' \
              "context:\n" \
              "\n" \
              '- GitLab instance: projects, groups, work_items, merge_requests, milestones, users, ' \
              "snippet_titles\n" \
              "- Group: projects, groups, work_items, merge_requests, milestones, users\n" \
              '- Project: blobs, work_items, merge_requests, wiki_blobs, commits, notes, milestones, ' \
              "users\n" \
              "\n" \
              "Examples:\n" \
              "- Use \"work_items\" to search for issues, tasks, epics, and other work items\n" \
              "- Use \"merge_requests\" to search for merge requests\n" \
              "- Use \"blobs\" to search code files\n" \
              "- Use \"notes\" to search comments across different content\n" \
              '- Use "commits" to search commit messages'
          },
          search: {
            type: 'string',
            description: 'The term to search for'
          },
          group_id: {
            type: 'string',
            description: 'Provide to search within a group. The ID or full path of the group'
          },
          project_id: {
            type: 'string',
            description: 'Provide to search within a project. The ID or full path of the project'
          },
          state: {
            type: 'string',
            description: "Filter results by state. Available states:\n" \
              "- Work items: opened, closed\n" \
              "- Merge requests: opened, closed, merged, locked\n" \
              "\n" \
              'Only applies to work_items and merge_requests scopes.'
          },
          confidential: {
            type: 'boolean',
            description: 'Filter results by confidentiality. Available for work_items scope; other scopes are ' \
              'ignored.'
          },
          order_by: {
            type: 'string',
            description: "Specify how to order search results.\n" \
              "- Allowed values: created_at only\n" \
              "- When omitted:\n  " \
              "* Basic search: sorted by created_at descending\n  " \
              '* Advanced search: sorted by relevance'
          },
          sort: {
            type: 'string',
            description: "Specify the sort direction for results. Works with order_by parameter\n" \
              '- Allowed values: asc, desc'
          },
          per_page: {
            type: 'integer',
            description: 'Number of items to list per page.',
            minimum: 1
          },
          page: {
            type: 'integer',
            description: 'Page number to retrieve.',
            minimum: 1
          }
        },
        required: %w[scope search],
        additionalProperties: false
      })
    end
  end

  describe '#execute' do
    let(:request) { nil }
    let(:params) { { arguments: arguments } }
    let(:mock_response) { { content: [{ type: 'text', text: 'Success' }], isError: false } }

    context 'with global search arguments' do
      let(:arguments) { { scope: 'work_items', search: 'test query' } }

      it 'selects the global search tool' do
        expect(mock_tool_global).to receive(:execute)
          .with(request: request, params: params, reject_unknown_arguments: false).and_return(mock_response)

        result = service.execute(request: request, params: params)

        expect(result).to eq(
          mock_response.merge(dispatch: { tool_name: 'gitlab_search_in_instance' })
        )
      end
    end

    context 'with group search arguments' do
      let(:arguments) { { scope: 'work_items', search: 'test query', group_id: 'test-group' } }
      let(:transformed_params) { { arguments: arguments.merge(id: 'test-group') } }

      it 'selects the group search tool and transforms arguments' do
        expect(mock_tool_group).to receive(:execute).with(request: request,
          params: transformed_params, reject_unknown_arguments: false).and_return(mock_response)

        result = service.execute(request: request, params: params)

        expect(result).to eq(
          mock_response.merge(dispatch: { tool_name: 'gitlab_search_in_group' })
        )
      end
    end

    context 'with project search arguments' do
      let(:arguments) { { scope: 'work_items', search: 'test query', project_id: 'test-project' } }
      let(:transformed_params) { { arguments: arguments.merge(id: 'test-project') } }

      it 'selects the project search tool and transforms arguments' do
        expect(mock_tool_project).to receive(:execute).with(request: request,
          params: transformed_params, reject_unknown_arguments: false).and_return(mock_response)

        result = service.execute(request: request, params: params)

        expect(result).to eq(
          mock_response.merge(dispatch: { tool_name: 'gitlab_search_in_project' })
        )
      end
    end

    context 'with both group_id and project_id' do
      let(:arguments) do
        { scope: 'work_items', search: 'test query', group_id: 'test-group', project_id: 'test-project' }
      end

      let(:transformed_params) { { arguments: arguments.merge(id: 'test-project') } }

      it 'prioritizes project search over group search' do
        expect(mock_tool_project).to receive(:execute).with(request: request,
          params: transformed_params, reject_unknown_arguments: false).and_return(mock_response)

        result = service.execute(request: request, params: params)

        expect(result).to eq(
          mock_response.merge(dispatch: { tool_name: 'gitlab_search_in_project' })
        )
      end
    end

    describe 'scope validation by search level' do
      let_it_be(:user) { create(:user) }
      let_it_be(:group) { create(:group, developers: [user]) }
      let_it_be(:project) { create(:project, group: group) }

      before do
        service.set_cred(current_user: user)
      end

      shared_examples 'rejects the scope before dispatch' do |expected_message|
        it 'returns a bad request error and executes no sub-tool' do
          tools.each { |tool| allow(tool).to receive(:execute) }

          result = service.execute(request: request, params: params)

          expect(result[:isError]).to be true
          expect(result[:reason]).to eq(:bad_request)
          expect(result[:content].first[:text]).to include(*expected_message)
          tools.each { |tool| expect(tool).not_to have_received(:execute) }
        end
      end

      context 'with a project-only scope and no container' do
        let(:arguments) { { scope: 'blobs', search: 'test query' } }

        it_behaves_like 'rejects the scope before dispatch',
          ["scope 'blobs' is not available for instance-wide search", 'Valid scopes:', 'provide project_id']
      end

      context 'with a project-only scope and a group_id' do
        let(:arguments) { { scope: 'commits', search: 'test query', group_id: group.full_path } }

        it_behaves_like 'rejects the scope before dispatch',
          ["scope 'commits' is not available for group search", 'Valid scopes:', 'provide project_id']
      end

      context 'with a global-only scope and a project_id' do
        let(:arguments) { { scope: 'snippet_titles', search: 'test query', project_id: project.full_path } }

        it_behaves_like 'rejects the scope before dispatch',
          ["scope 'snippet_titles' is not available for project search", 'Valid scopes:']

        it 'gives no hint because no narrower level supports the scope' do
          result = service.execute(request: request, params: params)

          expect(result[:content].first[:text]).not_to include('To use this scope')
        end
      end

      context 'with a project-only scope and a project_id' do
        let(:arguments) { { scope: 'commits', search: 'test query', project_id: project.full_path } }

        it 'dispatches to the project search tool' do
          expect(mock_tool_project).to receive(:execute).and_return(mock_response)

          result = service.execute(request: request, params: params)

          expect(result[:dispatch]).to eq(tool_name: 'gitlab_search_in_project')
        end
      end

      context 'with a container that cannot be resolved' do
        let(:arguments) { { scope: 'commits', search: 'test query', group_id: 'missing-group' } }

        it 'leaves the scope to the search endpoint' do
          expect(mock_tool_group).to receive(:execute).and_return(mock_response)

          result = service.execute(request: request, params: params)

          expect(result[:dispatch]).to eq(tool_name: 'gitlab_search_in_group')
        end
      end

      context 'with a container the user cannot read' do
        let_it_be(:private_group) { create(:group, :private) }
        let(:arguments) { { scope: 'commits', search: 'test query', group_id: private_group.full_path } }

        it 'leaves the scope to the search endpoint' do
          expect(mock_tool_group).to receive(:execute).and_return(mock_response)

          result = service.execute(request: request, params: params)

          expect(result[:dispatch]).to eq(tool_name: 'gitlab_search_in_group')
        end
      end

      context 'with work_items at every level' do
        {
          mock_tool_global: -> { {} },
          mock_tool_group: -> { { group_id: group.full_path } },
          mock_tool_project: -> { { project_id: project.full_path } }
        }.each do |tool_name, container|
          context "with #{tool_name}" do
            let(:arguments) { { scope: 'work_items', search: 'test query', **instance_exec(&container) } }

            it 'is accepted' do
              tool = public_send(tool_name)
              expect(tool).to receive(:execute).and_return(mock_response)

              result = service.execute(request: request, params: params)

              expect(result[:isError]).to be false
            end
          end
        end
      end
    end

    context 'when tool is not found' do
      let(:arguments) { { scope: 'work_items', search: 'test query' } }
      let(:service_with_empty_tools) { described_class.new(tools: []) }

      it 'returns error response' do
        result = service_with_empty_tools.execute(request: request, params: params)

        expect(result[:isError]).to be true

        expected_text = "Tool execution failed: search is not available on this GitLab instance " \
          "due to a server configuration problem."
        expect(result[:content].first[:text]).to eq(expected_text)
      end
    end

    context 'when validation fails' do
      let(:arguments) { { scope: 'issues' } }

      it 'returns validation error response' do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be true
        expect(result[:content].first[:text]).to include('Validation error:')
      end
    end

    context 'when tool execution fails' do
      let(:arguments) { { scope: 'work_items', search: 'test query' } }

      before do
        allow(mock_tool_global).to receive(:execute).and_raise(StandardError, 'Tool failed')
      end

      it 'returns execution error response' do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be true
        expect(result[:content].first[:text]).to eq('Tool execution failed: Tool failed')
      end
    end

    context 'when search_level is not supported' do
      let(:arguments) { { scope: 'work_items', search: 'test query' } }

      it 'raises an ArgumentError' do
        mock_level = instance_double(Search::Level, as_sym: :unsupported_value)
        allow(service).to receive(:search_level).and_return(mock_level)

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be true
        expect(result[:content].first[:text]).to eq('Validation error: Unsupported search level: unsupported_value')
      end
    end
  end
end
