# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::WorkItems::CreateSavedViewTool, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private, developers: user) }

  let(:params) { { group_id: group.id.to_s, name: 'Open bugs' } }
  let(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  describe 'versioning' do
    it 'registers version 0.1.0 with the create mutation', :aggregate_failures do
      expect(tool.version).to eq(Mcp::Tools::Concerns::Constants::VERSIONS[:v0_1_0])
      expect(tool.operation_name).to eq('workItemSavedViewCreate')
      expect(tool.graphql_operation).to include('mutation createSavedViewMcp')
    end
  end

  describe '#build_variables' do
    it 'fills in the defaults for the required mutation arguments' do
      expect(tool.build_variables).to eq(
        input: { namespacePath: group.full_path, name: 'Open bugs', filters: {}, displaySettings: {},
                 sort: 'CREATED_DESC', isPrivate: true }
      )
    end

    context 'with every argument' do
      let(:params) do
        {
          group_id: group.id.to_s,
          name: 'Open bugs',
          description: 'Bugs to fix',
          filters: { state: 'opened', label_name: ['bug'], not: { assignee_usernames: ['root'] } },
          display_settings: { 'viewMode' => 'board' },
          sort: 'TITLE_ASC',
          is_private: false
        }
      end

      it 'camelizes the filter keys and keeps is_private false' do
        expect(tool.build_variables[:input]).to eq(
          namespacePath: group.full_path,
          name: 'Open bugs',
          description: 'Bugs to fix',
          filters: { 'state' => 'opened', 'labelName' => ['bug'], 'not' => { 'assigneeUsernames' => ['root'] } },
          displaySettings: { 'viewMode' => 'board' },
          sort: 'TITLE_ASC',
          isPrivate: false
        )
      end
    end

    context 'without a name' do
      let(:params) { { group_id: group.id.to_s } }

      it 'raises an error' do
        expect { tool.build_variables }.to raise_error(ArgumentError, 'name is required when creating a saved view')
      end
    end

    context 'when more than one of url, project_id, and group_id is given' do
      let(:params) { { group_id: group.id.to_s, url: 'https://gitlab.example.com/groups/a', name: 'Open bugs' } }

      it 'raises an error' do
        expect { tool.build_variables }.to raise_error(
          ArgumentError, 'Provide exactly one of url, project_id, or group_id (got url, group_id)'
        )
      end
    end
  end

  describe '#execute', :aggregate_failures do
    let_it_be(:label) { create(:group_label, group: group, title: 'bug') }

    let(:params) do
      { group_id: group.id.to_s, name: 'Open bugs', filters: { state: 'opened', label_name: ['bug'] } }
    end

    it 'creates the saved view and returns it' do
      result = nil

      expect { result = tool.execute }.to change { WorkItems::SavedViews::SavedView.count }.by(1)

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to include(
        'id' => WorkItems::SavedViews::SavedView.last.id,
        'name' => 'Open bugs',
        'filters' => { 'state' => 'opened', 'labelName' => ['bug'] },
        'filterWarnings' => [],
        'sort' => 'CREATED_DESC',
        'isPrivate' => true
      )
    end

    context 'when a filter value matches nothing' do
      let(:params) do
        { group_id: group.id.to_s, name: 'Open bugs', filters: { label_name: ['bug'], milestone_title: ['v99'] } }
      end

      it 'warns that the filter was not saved' do
        result = tool.execute

        expect(result[:structuredContent]['filters']).to eq('labelName' => ['bug'])
        expect(result[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'milestoneTitle', 'message' => 'No matching value found, so this filter was not saved.' }]
        )
      end
    end

    context 'when one of several values in a filter matches nothing' do
      let(:params) { { group_id: group.id.to_s, name: 'Open bugs', filters: { label_name: %w[bug nope] } } }

      it 'warns that only the matching values were saved' do
        result = tool.execute

        expect(result[:structuredContent]['filters']).to eq('labelName' => ['bug'])
        expect(result[:structuredContent]['filterWarnings']).to eq(
          [{
            'field' => 'labelName',
            'message' => 'Some values matched nothing, so only the matching values were saved.'
          }]
        )
      end
    end

    context 'when a filter repeats a value' do
      let(:params) { { group_id: group.id.to_s, name: 'Open bugs', filters: { label_name: %w[bug bug] } } }

      it 'does not warn' do
        result = tool.execute

        expect(result[:structuredContent]['filters']).to eq('labelName' => ['bug'])
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'when a filter repeats a username in a different case' do
      let(:params) do
        { group_id: group.id.to_s, name: 'Mine',
          filters: { assignee_usernames: [user.username, user.username.upcase] } }
      end

      it 'does not warn' do
        result = tool.execute

        expect(result[:structuredContent]['filters']).to eq('assigneeUsernames' => [user.username])
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'when a filter is an empty list or null' do
      let(:params) do
        { group_id: group.id.to_s, name: 'Open bugs',
          filters: { label_name: [], milestone_title: nil, not: { label_name: [] } } }
      end

      it 'does not warn' do
        expect(tool.execute[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'when a negated filter value matches nothing' do
      let(:params) { { group_id: group.id.to_s, name: 'Open bugs', filters: { not: { label_name: ['nope'] } } } }

      it 'warns with the nested field name' do
        result = tool.execute

        expect(result[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'not.labelName', 'message' => 'No matching value found, so this filter was not saved.' }]
        )
      end
    end

    context 'when the API already warns about a dropped filter' do
      let(:params) do
        { group_id: group.id.to_s, name: 'Customer', filters: { crm_contact_id: non_existing_record_id.to_s } }
      end

      it 'returns only the API warning' do
        expect(tool.execute[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'crm_contact_id', 'message' => 'CRM contact not found' }]
        )
      end
    end

    context 'when the API already warns about a dropped hierarchy filter' do
      let(:params) do
        {
          group_id: group.id.to_s, name: 'Children',
          filters: { hierarchy_filters: { parent_ids: ["gid://gitlab/WorkItem/#{non_existing_record_id}"] } }
        }
      end

      it 'returns only the API warning' do
        expect(tool.execute[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'parent_ids', 'message' => '1 parent work item(s) not found' }]
        )
      end
    end

    context 'with a false boolean filter' do
      let(:params) { { group_id: group.id.to_s, name: 'Public only', filters: { confidential: false } } }

      it 'saves it without a warning' do
        result = tool.execute

        expect(result[:structuredContent]['filters']).to eq('confidential' => false)
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'when the user can read the group but cannot create saved views in it' do
      let_it_be(:public_group) { create(:group, :public) }

      let(:params) { { group_id: public_group.id.to_s, name: 'Open bugs' } }

      it 'returns an access error' do
        result = nil

        expect { result = tool.execute }.not_to change { WorkItems::SavedViews::SavedView.count }

        expect(result[:isError]).to be(true)
        expect(result[:reason]).to eq(:unauthorized)
        expect(result[:content].first[:text]).to eq(
          'Saved view or namespace not found: it does not exist or you do not have access to it.'
        )
      end
    end

    context 'when the name is longer than the model allows' do
      let(:params) { { group_id: group.id.to_s, name: 'a' * 141 } }

      it 'returns the mutation errors' do
        result = nil

        expect { result = tool.execute }.not_to change { WorkItems::SavedViews::SavedView.count }

        expect(result[:isError]).to be(true)
        expect(result[:reason]).to eq(:bad_request)
        expect(result[:content].first[:text]).to eq('Name is too long (maximum is 140 characters)')
      end
    end

    context 'when the mutation returns no saved view and no errors' do
      before do
        allow(GitlabSchema).to receive(:execute).and_return(
          { 'data' => { 'workItemSavedViewCreate' => { 'savedView' => nil, 'errors' => [] } } }
        )
      end

      it 'returns an error' do
        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to eq('Operation returned no data')
      end
    end

    context 'when the token can create saved views but not read them' do
      before do
        allow(GitlabSchema).to receive(:execute) do
          ::Current.add_granular_denied_permissions([:read_work_item_saved_view])
          { 'data' => { 'workItemSavedViewCreate' => { 'savedView' => nil, 'errors' => [] } } }
        end
      end

      it 'reports the completed write and warns against repeating it', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(false)
        expect(result[:content].first[:text]).to include(
          'Operation completed successfully.',
          'The token needs these permissions to read the result:',
          'Do not repeat this operation: it has already succeeded.'
        )
        expect(result[:structuredContent]).to be_empty
      end
    end
  end
end
