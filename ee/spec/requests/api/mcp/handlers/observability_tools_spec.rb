# frozen_string_literal: true

require 'spec_helper'

# rubocop:disable RSpec/SpecFilePathFormat -- covers several MCP handlers, so no single handler class matches
RSpec.describe API::Mcp, 'Observability tools', feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, developers: [user]) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:access_token) { create(:oauth_access_token, user: user, scopes: [:mcp]) }
  let_it_be(:setting) do
    create(:observability_group_o11y_setting, group: group, o11y_service_url: 'https://tenant.gitlab-o11y.com')
  end

  let(:toolset_header) { { 'X-Gitlab-Enabled-Mcp-Server-Toolsets' => 'observability' } }

  def post_mcp(method, params: nil, headers: toolset_header)
    post api('/mcp', user, oauth_access_token: access_token),
      params: { jsonrpc: '2.0', method: method, id: '1', params: params }.compact, headers: headers, as: :json
  end

  def call_list_fields
    post_mcp('tools/call', headers: {}, params: {
      name: 'list_observability_fields',
      arguments: { project_id: project.full_path, signal: 'logs' }
    })
  end

  describe 'tools/list' do
    it 'lists the observability tools when the toolset is requested', :aggregate_failures do
      post_mcp('tools/list')

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.dig('result', 'tools').pluck('name'))
        .to include('list_observability_fields', 'get_observability_aggregates')
      tool = json_response.dig('result', 'tools').find { |t| t['name'] == 'list_observability_fields' }
      expect(tool).to include(
        'annotations' => { 'title' => 'List observability fields', 'readOnlyHint' => true,
                           'idempotentHint' => true, 'openWorldHint' => false },
        '_meta' => { 'com.gitlab/toolset' => 'observability', 'com.gitlab/version' => '0.1.0' }
      )
    end

    context 'when the tools are not listed' do
      where(:request_headers, :flag_enabled) do
        {}                   | true
        ref(:toolset_header) | false
      end

      with_them do
        before do
          stub_feature_flags(mcp_observability_tools: flag_enabled)
        end

        it 'does not list them' do
          post_mcp('tools/list', headers: request_headers)

          expect(json_response.dig('result', 'tools').pluck('name')).not_to include('list_observability_fields')
        end
      end
    end
  end

  describe 'tools/call' do
    it 'reads field names from the instance as the user', :aggregate_failures do
      stub_request(:get, 'https://tenant.gitlab-o11y.com/api/v1/fields/keys')
        .with(query: hash_including(signal: 'logs'), headers: { 'X-Gitlab-Source-Type' => 'mcp' })
        .to_return(
          status: 200,
          body: Gitlab::Json.dump(status: 'success', data: { keys: { 'service.name' => [{ name: 'service.name' }] } }),
          headers: { 'Content-Type' => 'application/json' }
        )

      call_list_fields

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.dig('result', 'isError')).to be(false)
      expect(json_response.dig('result', 'structuredContent', 'keys')).to eq([{ 'name' => 'service.name' }])
    end

    context 'with a deny rule on another project in the group' do
      let_it_be(:denied_project) { create(:project, group: group) }

      before do
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: group)
        create(:ai_tool_rule, namespace: group, project: denied_project, tool_name: 'list_observability_fields',
          local_access: :deny)
      end

      it 'denies a call that names a different project, since results cover the whole group', :aggregate_failures do
        call_list_fields

        expect(json_response.dig('result', 'isError')).to be(true)
        expect(json_response.dig('result', 'content', 0, 'text')).to eq(
          "list_observability_fields is denied by a Deny rule in #{denied_project.full_path}."
        )
        expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
      end

      context 'when the user cannot read Observability in the group' do
        let_it_be(:user) { create(:user, reporter_of: group) }
        let_it_be(:access_token) { create(:oauth_access_token, user: user, scopes: [:mcp]) }

        it 'returns the usual unauthorized error, not the deny rule' do
          call_list_fields

          expect(json_response.dig('result', 'content', 0, 'text'))
            .to eq('Tool execution failed: list_observability_fields: not found or access denied')
        end
      end
    end

    it 'returns a rate limit error without contacting the instance when the user is throttled',
      :aggregate_failures do
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_call_original
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(anything, user, :observability_mcp_query, hash_including(scope: { user: user })).and_return(true)

      call_list_fields

      expect(json_response.dig('result', 'isError')).to be(true)
      expect(json_response.dig('result', 'structuredContent', 'error', 'type')).to eq('rate_limited')
      expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
    end

    context 'when the mcp_observability_tools flag is disabled' do
      before do
        stub_feature_flags(mcp_observability_tools: false)
      end

      it 'refuses the call without contacting the instance', :aggregate_failures do
        call_list_fields

        expect(json_response.dig('result', 'isError')).to be(true)
        expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
      end
    end
  end
end
# rubocop:enable RSpec/SpecFilePathFormat
