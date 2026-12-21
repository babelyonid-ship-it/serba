# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'MCP granular token authorization for EE tools', feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group, developers: [user]) }
  let_it_be(:gitlab_credits) { create(:gitlab_subscription_add_on_purchase, :gitlab_credits, :self_managed) }

  let(:project_permissions) { [] }
  let(:user_permissions) { [] }
  let(:project_scopes) do
    next [] if project_permissions.empty?

    [{ boundary: ::Authz::Boundary.for(project), permissions: project_permissions }]
  end

  let(:pat) do
    create(:granular_pat,
      user: user,
      boundary: ::Authz::Boundary.for(:user),
      permissions: %i[execute_mcp_tool read_ai_catalog_item] + user_permissions,
      additional_scopes: project_scopes
    )
  end

  subject(:tool_result) do
    post api('/mcp', personal_access_token: pat),
      params: { jsonrpc: '2.0', method: 'tools/call', id: '1', params: tool_params }, as: :json

    json_response['result']
  end

  before do
    stub_application_setting(instance_level_ai_beta_features_enabled: true, duo_features_enabled: true)
  end

  shared_examples 'a user memory tool enforcing granular token permissions' do |permission|
    it 'denies a token without the user memory permission' do
      expect(tool_result['isError']).to be(true)
    end

    context 'when the token has the user memory permission' do
      let(:user_permissions) { [permission] }

      it 'runs the tool' do
        expect(tool_result['isError']).to be(false)
      end
    end
  end

  context 'with the get_user_memory tool' do
    let(:tool_params) { { name: 'get_user_memory', arguments: { project_id: project.full_path } } }

    it_behaves_like 'a user memory tool enforcing granular token permissions', :read_ai_user_memory
  end

  context 'with the save_user_memory tool' do
    let(:tool_params) do
      {
        name: 'save_user_memory',
        arguments: { project_id: project.full_path, content: 'note', version: Digest::SHA256.hexdigest('') }
      }
    end

    it_behaves_like 'a user memory tool enforcing granular token permissions', :update_ai_user_memory
  end

  context 'with the list_observability_fields tool' do
    let_it_be(:o11y_group) { create(:group, developers: [user]) }
    let_it_be(:o11y_project) { create(:project, group: o11y_group) }
    let_it_be(:o11y_setting) do
      create(:observability_group_o11y_setting, group: o11y_group, o11y_service_url: 'https://tenant.gitlab-o11y.com')
    end

    let(:tool_params) do
      { name: 'list_observability_fields', arguments: { project_id: o11y_project.full_path, signal: 'logs' } }
    end

    before do
      stub_request(:get, %r{\Ahttps://tenant\.gitlab-o11y\.com/api/v1/fields/keys})
        .to_return(
          status: 200,
          body: Gitlab::Json.dump(status: 'success', data: { keys: {} }),
          headers: { 'Content-Type' => 'application/json' }
        )
    end

    it 'names the missing permission without contacting the instance', :aggregate_failures do
      expect(tool_result['isError']).to be(true)
      expect(tool_result.dig('content', 0, 'text')).to include('[Observability Data: Read]')
      expect(a_request(:any, /gitlab-o11y/)).not_to have_been_made
    end

    context 'when the token can read Observability data on the group' do
      let(:project_scopes) do
        [{ boundary: ::Authz::Boundary.for(o11y_group), permissions: %i[read_observability_data] }]
      end

      it 'runs the tool' do
        expect(tool_result['isError']).to be(false)
      end
    end
  end

  context 'with the project memory tools' do
    let(:memory) { create(:ai_project_memory, project: project, user: user) }

    before do
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
      ::Ai::Setting.for_organization(project.organization).update!(duo_project_memory_enabled: true)
    end

    shared_examples 'a project memory tool enforcing granular token permissions' do |permission, label|
      context 'when the token can only read the project' do
        let(:project_permissions) { [:read_project] }

        it 'names the missing permission', :aggregate_failures do
          expect(tool_result['isError']).to be(true)
          expect(tool_result.dig('content', 0, 'text')).to include(label)
        end
      end

      context 'when the token has the project memory permission' do
        let(:project_permissions) { [:read_project, permission] }

        it 'runs the tool' do
          expect(tool_result['isError']).to be(false)
        end
      end
    end

    context 'with list_project_memories' do
      let(:tool_params) { { name: 'list_project_memories', arguments: { project_id: project.full_path } } }

      it_behaves_like 'a project memory tool enforcing granular token permissions', :read_ai_project_memory,
        'AI project memory: Read'
    end

    context 'with save_project_memory' do
      let(:tool_params) do
        { name: 'save_project_memory', arguments: { project_id: project.full_path, summary: 'Note', content: 'Text' } }
      end

      it_behaves_like 'a project memory tool enforcing granular token permissions', :create_ai_project_memory,
        'AI project memory: Create'
    end

    context 'with get_project_memory' do
      let(:tool_params) do
        { name: 'get_project_memory', arguments: { project_id: project.full_path, memory_ids: [memory.opaque_id] } }
      end

      it_behaves_like 'a project memory tool enforcing granular token permissions', :read_ai_project_memory,
        'AI project memory: Read'
    end

    context 'with delete_project_memory' do
      let(:tool_params) do
        { name: 'delete_project_memory', arguments: { project_id: project.full_path, memory_id: memory.opaque_id } }
      end

      it_behaves_like 'a project memory tool enforcing granular token permissions', :delete_ai_project_memory,
        'AI project memory: Delete'
    end

    context 'when a save_project_memory token can write but not read project memory' do
      let(:project_permissions) { %i[read_project create_ai_project_memory] }
      let(:tool_params) do
        { name: 'save_project_memory', arguments: { project_id: project.full_path, summary: 'Note', content: 'Text' } }
      end

      it 'saves the entry and names the missing read permission', :aggregate_failures do
        expect { tool_result }.to change { Ai::ProjectMemory.for_user_and_project(user, project).count }.by(1)
        expect(tool_result['isError']).to be(false)
        expect(tool_result.dig('content', 0, 'text')).to include('AI project memory: Read', 'Do not repeat')
      end
    end
  end

  context 'with the list_duo_agents_and_flows tool and include_triggers' do
    let_it_be(:consumer) do
      create(:ai_catalog_item_consumer, :child_item_consumer,
        project: project,
        item: create(:ai_catalog_flow, :with_released_version, project: project, name: 'Triggered flow'))
    end

    let_it_be(:trigger) do
      create(:ai_flow_trigger, :for_catalog_consumer, project: project, ai_catalog_item_consumer: consumer)
    end

    let(:tool_params) do
      {
        name: 'list_duo_agents_and_flows',
        arguments: { project_id: project.full_path, item_type: 'flow', include_triggers: true }
      }
    end

    let(:flow) do
      tool_result.dig('structuredContent', 'items').find { |item| item['name'] == 'Triggered flow' }
    end

    context 'when the token can read the flows but not their triggers' do
      let(:project_permissions) { %i[read_project read_ai_catalog_item_consumer] }

      it 'returns null triggers, so the flow does not look untriggered', :aggregate_failures do
        expect(tool_result['isError']).to be(false)
        expect(flow).to include('triggers' => nil)
      end
    end

    context 'when the token can also read the flow triggers' do
      let(:project_permissions) { %i[read_project read_ai_catalog_item_consumer read_ai_flow_trigger] }

      it 'returns the triggers of the flow' do
        expect(flow['triggers']).to contain_exactly(a_hash_including('id' => trigger.id))
      end
    end
  end
end
