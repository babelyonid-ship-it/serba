# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::McpServers::RefreshToolsService, feature_category: :ai_governance do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be_with_reload(:mcp_server) { create(:ai_catalog_mcp_server, organization: organization) }

  let(:namespace) { group }
  let(:headers) { { Authorization: 'Bearer group-token' } }
  let(:client) { instance_double(Ai::Catalog::McpServers::ToolsClient) }
  let(:served_tools) do
    [
      { 'name' => 'search', 'description' => 'Searches the issues of a project' },
      { 'name' => 'get_issue', 'description' => 'Reads one issue' }
    ]
  end

  subject(:result) { described_class.new(mcp_server: mcp_server, namespace: namespace, headers: headers).execute }

  def saved_tools
    Ai::Catalog::ExternalMcpServerTool.for_server(group, mcp_server)
  end

  before do
    allow(Ai::Catalog::McpServers::ToolsClient).to receive(:new).and_return(client)
    allow(client).to receive(:list_tools).and_return(served_tools)
  end

  it 'saves the name and description of each tool for the group' do
    expect(result).to be_success
    expect(result.payload).to eq(tool_names: %w[get_issue search])
    expect(saved_tools).to contain_exactly(
      have_attributes(name: 'search', description: 'Searches the issues of a project'),
      have_attributes(name: 'get_issue', description: 'Reads one issue')
    )
  end

  it 'calls the server with the headers it was given' do
    result

    expect(Ai::Catalog::McpServers::ToolsClient).to have_received(:new).with(url: mcp_server.url, headers: headers)
  end

  it 'leaves the tools saved for other groups alone' do
    other_tool = create(:ai_catalog_external_mcp_server_tool, mcp_server: mcp_server, name: 'old_tool')

    result

    expect { other_tool.reload }.not_to raise_error
  end

  context 'when tools are already saved' do
    let!(:kept_tool) do
      create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server, name: 'search',
        description: 'An old description')
    end

    let!(:dropped_tool) do
      create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server, name: 'old_tool')
    end

    it 'updates the tools the server still serves and removes the rest' do
      result

      expect(kept_tool.reload.description).to eq('Searches the issues of a project')
      expect(saved_tools.pluck(:name)).to contain_exactly('search', 'get_issue')
      expect { dropped_tool.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  context 'when the server serves no tools' do
    let(:served_tools) { [] }

    before do
      create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server)
    end

    it 'removes the tools saved for the group' do
      expect(result).to be_success
      expect(saved_tools).to be_empty
    end
  end

  context 'when some entries are not valid tools' do
    let(:served_tools) do
      [
        { 'name' => 'search' },
        { 'name' => 'search' },
        { 'name' => '' },
        { 'name' => 'a' * (Ai::Catalog::ExternalMcpServerTool::NAME_MAX_LENGTH + 1) },
        { 'name' => "search\u0000" },
        { 'name' => "s\u202Eearch" },
        { 'name' => 'search issues' },
        { 'name' => 42 },
        { 'description' => 'A tool without a name' },
        'not a tool'
      ]
    end

    it 'saves each valid name once' do
      result

      expect(saved_tools.pluck(:name)).to eq(['search'])
    end
  end

  context 'when a description does not fit the column as it is' do
    where(:description, :saved_description) do
      [
        [nil, nil],
        ['', nil],
        [42, nil],
        ["Searches\u0000 issues", 'Searches issues'],
        ['a' * 3000, "#{'a' * 2045}..."]
      ]
    end

    with_them do
      let(:served_tools) { [{ 'name' => 'search', 'description' => description }] }

      it 'saves a description that fits' do
        result

        expect(saved_tools.sole.description).to eq(saved_description)
      end
    end
  end

  context 'when the server serves more tools than the limit' do
    let(:served_tools) { [{ 'name' => 'first' }, { 'name' => 'second' }, { 'name' => 'third' }] }
    let!(:saved_tool) { create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server) }

    before do
      stub_const("#{described_class}::MAX_TOOLS", 2)
    end

    it 'returns an error and keeps the saved tools' do
      expect(result).to be_error
      expect(result.message).to eq('MCP server serves more than 2 tools')
      expect(saved_tools).to contain_exactly(saved_tool)
    end
  end

  context 'when the namespace cannot hold tools for the server' do
    let_it_be(:subgroup) { create(:group, parent: group) }
    let_it_be(:user_namespace) { create(:user_namespace, organization: organization) }
    let_it_be(:group_in_other_organization) { create(:group) }

    where(:namespace) do
      [
        [ref(:subgroup)],
        [ref(:user_namespace)],
        [ref(:group_in_other_organization)]
      ]
    end

    with_them do
      it 'returns an error without calling the server' do
        expect(result).to be_error
        expect(result.message).to eq('Resource is unavailable')
        expect(Ai::Catalog::McpServers::ToolsClient).not_to have_received(:new)
      end
    end
  end

  context 'when the governed_external_mcp_servers flag is disabled' do
    before do
      stub_feature_flags(governed_external_mcp_servers: false)
    end

    it 'returns an error without calling the server' do
      expect(result).to be_error
      expect(result.message).to eq('Resource is unavailable')
      expect(Ai::Catalog::McpServers::ToolsClient).not_to have_received(:new)
    end
  end

  context 'when the server cannot be reached' do
    let!(:saved_tool) { create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server) }

    where(:error) do
      [
        Ai::Catalog::McpServers::ToolsClient::Error.new('MCP server responded with HTTP 401'),
        Gitlab::HTTP::BlockedUrlError.new('URL is blocked'),
        Gitlab::HTTP::ResponseSizeTooLarge.new('Response size over 1048576 bytes'),
        Gitlab::HTTP::SilentModeBlockedError.new('only get, head, options, and trace methods are allowed'),
        Net::ReadTimeout.new
      ]
    end

    with_them do
      before do
        allow(client).to receive(:list_tools).and_raise(error)
        allow(Gitlab::AppJsonLogger).to receive(:warn)
      end

      it 'returns an error and keeps the saved tools' do
        expect(result).to be_error
        expect(result.message).to eq(error.message)
        expect(saved_tools).to contain_exactly(saved_tool)
      end

      it 'logs the failure' do
        result

        expect(Gitlab::AppJsonLogger).to have_received(:warn).with(
          Labkit::Fields::CLASS_NAME => described_class.name,
          Labkit::Fields::LOG_MESSAGE => 'Failed to refresh the tools of an MCP server',
          Labkit::Fields::GL_NAMESPACE_ID => group.id,
          Labkit::Fields::ERROR_MESSAGE => error.message,
          'mcp_server_id' => mcp_server.id
        )
      end
    end
  end
end
