# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::McpServers::ToolsClient, feature_category: :ai_governance do
  let(:url) { 'https://mcp.example.com/mcp' }
  let(:session_id) { 'session-123' }
  let(:server_protocol_version) { described_class::PROTOCOL_VERSION }

  let!(:initialize_request) do
    stub_mcp_request('method' => 'initialize')
      .with(headers: { 'Authorization' => 'Bearer user-token' })
      .to_return(json_response(0, { protocolVersion: server_protocol_version }))
  end

  let!(:initialized_notification) do
    stub_mcp_request('method' => 'notifications/initialized').to_return(status: 202)
  end

  subject(:list_tools) { described_class.new(url: url, headers: { Authorization: 'Bearer user-token' }).list_tools }

  def stub_mcp_request(body)
    stub_full_request(url, method: :post, port: 443).with(body: hash_including(body))
  end

  def json_response(id, result, headers: { 'Mcp-Session-Id' => session_id })
    {
      status: 200,
      headers: { 'Content-Type' => 'application/json' }.merge(headers),
      body: { jsonrpc: '2.0', id: id, result: result }.to_json
    }
  end

  def stub_tools_page(result)
    stub_mcp_request('method' => 'tools/list').to_return(json_response(1, result))
  end

  context 'when the server answers with JSON' do
    let!(:tools_request) do
      stub_mcp_request('method' => 'tools/list', 'params' => {})
        .with(headers: {
          'Authorization' => 'Bearer user-token',
          'Mcp-Session-Id' => session_id,
          'MCP-Protocol-Version' => described_class::PROTOCOL_VERSION
        })
        .to_return(json_response(1, { tools: [{ name: 'search' }, { name: 'get_issue' }] }))
    end

    it 'returns the tools the server serves' do
      expect(list_tools).to eq([{ 'name' => 'search' }, { 'name' => 'get_issue' }])
    end

    it 'opens a session before it lists the tools' do
      list_tools

      expect(initialize_request).to have_been_requested.once
      expect(initialized_notification).to have_been_requested.once
      expect(tools_request).to have_been_requested.once
    end
  end

  context 'when the server agrees on an older protocol version' do
    let(:server_protocol_version) { '2025-03-26' }

    let!(:tools_request) do
      stub_mcp_request('method' => 'tools/list')
        .with(headers: { 'MCP-Protocol-Version' => '2025-03-26' })
        .to_return(json_response(1, { tools: [] }))
    end

    it 'sends the version the server agreed on' do
      list_tools

      expect(tools_request).to have_been_requested.once
    end
  end

  context 'when the server answers with a protocol version that is not a date' do
    where(:server_protocol_version) do
      [
        [nil],
        ['latest']
      ]
    end

    with_them do
      let!(:tools_request) do
        stub_mcp_request('method' => 'tools/list')
          .with(headers: { 'MCP-Protocol-Version' => described_class::PROTOCOL_VERSION })
          .to_return(json_response(1, { tools: [] }))
      end

      it 'sends the version GitLab asked for' do
        list_tools

        expect(tools_request).to have_been_requested.once
      end
    end
  end

  context 'when the server does not use sessions' do
    let!(:initialize_request) do
      stub_mcp_request('method' => 'initialize')
        .to_return(json_response(0, { protocolVersion: server_protocol_version }, headers: {}))
    end

    let!(:tools_request) do
      stub_mcp_request('method' => 'tools/list')
        .with { |request| !request.headers.key?('Mcp-Session-Id') }
        .to_return(json_response(1, { tools: [{ name: 'search' }] }, headers: {}))
    end

    it 'lists the tools without a session ID' do
      expect(list_tools).to eq([{ 'name' => 'search' }])
    end
  end

  context 'when the server answers with an event stream' do
    before do
      stub_mcp_request('method' => 'tools/list').to_return(
        status: 200,
        headers: { 'Content-Type' => 'text/event-stream' },
        body: <<~STREAM
          id: priming
          data:

          event: message
          data: {"jsonrpc":"2.0","id":1,"method":"ping"}

          event: message
          data: {"jsonrpc":"2.0","method":"notifications/message","params":{"level":"info"}}

          event: message
          data: {"jsonrpc":"2.0","id":1,"result":{"tools":[{"name":"search"}]}}

        STREAM
      )
    end

    it 'skips events that are not the response and reads the response' do
      expect(list_tools).to eq([{ 'name' => 'search' }])
    end
  end

  context 'when the tools span several pages' do
    before do
      stub_mcp_request('method' => 'tools/list', 'params' => {})
        .to_return(json_response(1, { tools: [{ name: 'search' }], nextCursor: 'page-2' }))
      stub_mcp_request('method' => 'tools/list', 'params' => { 'cursor' => 'page-2' })
        .to_return(json_response(2, { tools: [{ name: 'get_issue' }] }))
    end

    it 'follows the cursor to the last page' do
      expect(list_tools).to eq([{ 'name' => 'search' }, { 'name' => 'get_issue' }])
    end
  end

  context 'when the server still has pages after the page limit' do
    let!(:tools_request) do
      stub_mcp_request('method' => 'tools/list').to_return do |request|
        id = Gitlab::Json::SafeParser.parse(request.body)['id']

        json_response(id, { tools: [{ name: "tool_#{id}" }], nextCursor: 'more' })
      end
    end

    it 'raises an error instead of returning part of the list' do
      expect { list_tools }.to raise_error(
        described_class::Error, "MCP server listed more than #{described_class::MAX_PAGES} pages of tools"
      )
      expect(tools_request).to have_been_requested.times(described_class::MAX_PAGES)
    end
  end

  context 'when the server redirects the request' do
    let!(:redirect_target) do
      stub_full_request('https://other.example.com/mcp', ip_address: '93.184.215.14', method: :post, port: 443)
    end

    before do
      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 307, headers: { 'Location' => 'https://other.example.com/mcp' })
    end

    it 'does not follow the redirect' do
      expect { list_tools }.to raise_error(described_class::Error, 'MCP server responded with HTTP 307')
      expect(redirect_target).not_to have_been_requested
    end
  end

  context 'when the server rejects the request' do
    before do
      stub_mcp_request('method' => 'tools/list').to_return(status: 401)
    end

    it 'raises an error with the status' do
      expect { list_tools }.to raise_error(described_class::Error, 'MCP server responded with HTTP 401')
    end
  end

  context 'when a response is larger than the size limit' do
    before do
      stub_const("#{described_class}::MAX_RESPONSE_BYTES", 512)
      stub_tools_page(tools: [{ name: 'search', description: 'a' * 1024 }])
    end

    it 'raises an error instead of reading the whole body' do
      expect { list_tools }.to raise_error(Gitlab::HTTP::ResponseSizeTooLarge)
    end
  end

  context 'when the server returns a JSON-RPC error' do
    where(:rpc_error) do
      [
        [{ code: -32601, message: 'Method not found' }],
        ['Method not found']
      ]
    end

    with_them do
      before do
        stub_mcp_request('method' => 'tools/list').to_return(
          status: 200,
          headers: { 'Content-Type' => 'application/json' },
          body: { jsonrpc: '2.0', id: 1, error: rpc_error }.to_json
        )
      end

      it 'raises an error with the message' do
        expect { list_tools }.to raise_error(described_class::Error, 'MCP server returned an error: Method not found')
      end
    end
  end

  context 'when the server answers a different request' do
    before do
      stub_mcp_request('method' => 'tools/list').to_return(json_response(99, { tools: [{ name: 'search' }] }))
    end

    it 'raises an error' do
      expect { list_tools }.to raise_error(described_class::Error, 'MCP server sent no response to the request')
    end
  end

  context 'when a response has bytes that are not valid UTF-8' do
    let(:message) do
      { jsonrpc: '2.0', id: 1, result: { tools: [{ name: 'search', description: 'Finds INVALID issues' }] } }
        .to_json.b.sub('INVALID', "\xFF".b)
    end

    it 'replaces the invalid bytes in a JSON response with no charset' do
      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: message)

      expect(list_tools).to eq([{ 'name' => 'search', 'description' => "Finds \uFFFD issues" }])
    end

    it 'replaces the invalid bytes in a JSON response that declares UTF-8' do
      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 200, headers: { 'Content-Type' => 'application/json; charset=utf-8' }, body: message)

      expect(list_tools).to eq([{ 'name' => 'search', 'description' => "Finds \uFFFD issues" }])
    end

    it 'replaces the invalid bytes in an event stream' do
      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 200, headers: { 'Content-Type' => 'text/event-stream' }, body: "data: #{message}\n\n")

      expect(list_tools).to eq([{ 'name' => 'search', 'description' => "Finds \uFFFD issues" }])
    end
  end

  context 'when a response escapes a lone surrogate' do
    before do
      message = { jsonrpc: '2.0', id: 1, result: { tools: [{ name: 'INVALID', description: 'Finds INVALID issues' }] } }
        .to_json.gsub('INVALID') { '\ud800' }

      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: message)
    end

    it 'replaces the bytes the escape decodes to' do
      expect(list_tools).to eq(
        [{ 'name' => "\uFFFD\uFFFD\uFFFD", 'description' => "Finds \uFFFD\uFFFD\uFFFD issues" }]
      )
    end
  end

  context 'when the response is not JSON' do
    before do
      stub_mcp_request('method' => 'tools/list')
        .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: 'not json')
    end

    it 'raises an error' do
      expect { list_tools }.to raise_error(described_class::Error, 'MCP server sent no response to the request')
    end
  end

  context 'when the result is not an object' do
    before do
      stub_tools_page(nil)
    end

    it 'raises an error' do
      expect { list_tools }.to raise_error(described_class::Error, 'MCP server sent a result that is not an object')
    end
  end

  context 'when the tools list is not an array' do
    where(:result) do
      [
        [{ tools: 'search' }],
        [{}]
      ]
    end

    with_them do
      before do
        stub_tools_page(result)
      end

      it 'raises an error' do
        expect { list_tools }.to raise_error(
          described_class::Error, 'MCP server sent a tools list that is not an array'
        )
      end
    end
  end
end
