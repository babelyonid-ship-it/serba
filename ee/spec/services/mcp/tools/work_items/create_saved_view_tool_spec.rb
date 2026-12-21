# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::WorkItems::CreateSavedViewTool, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private, developers: user) }

  let(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  subject(:result) { tool.execute }

  before do
    stub_licensed_features(work_item_status: true)
  end

  describe '#execute', :aggregate_failures do
    context 'with a status filter by name' do
      let(:params) { { group_id: group.id.to_s, name: 'To do', filters: { status: { name: 'To do' } } } }

      it 'saves the status without a filter warning' do
        expect(result[:structuredContent]['filters']).to eq('status' => { 'name' => 'To do' })
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'with a status filter by ID' do
      let(:status) { WorkItems::Statuses::SystemDefined::Status.find(1) }
      let(:params) do
        { group_id: group.id.to_s, name: 'To do', filters: { status: { id: status.to_global_id.to_s } } }
      end

      it 'saves the status without a filter warning' do
        expect(result[:structuredContent]['filters']).to eq('status' => { 'name' => status.name })
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end

    context 'with a status filter by an unknown name' do
      let(:params) { { group_id: group.id.to_s, name: 'To do', filters: { status: { name: 'Nope' } } } }

      it 'warns that the filter was not saved' do
        expect(result[:structuredContent]['filters']).to be_empty
        expect(result[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'status', 'message' => 'No matching value found, so this filter was not saved.' }]
        )
      end
    end

    context 'with a custom field filter that matches nothing' do
      let(:unknown_custom_field) { [{ custom_field_name: 'Nope', selected_option_values: ['Nope'] }] }
      let(:params) do
        {
          group_id: group.id.to_s, name: 'Custom',
          filters: { custom_field: unknown_custom_field, not: { custom_field: unknown_custom_field } }
        }
      end

      it 'warns that the filter was not saved' do
        expect(result[:structuredContent]['filterWarnings']).to eq(
          [
            { 'field' => 'customField', 'message' => 'No matching value found, so this filter was not saved.' },
            { 'field' => 'not.customField', 'message' => 'No matching value found, so this filter was not saved.' }
          ]
        )
      end
    end

    context 'with a custom field filter where only some options match' do
      let_it_be(:custom_field) { create(:custom_field, namespace: group, name: 'Priority') }
      let_it_be(:high) { create(:custom_field_select_option, custom_field: custom_field, value: 'High') }

      let(:params) do
        {
          group_id: group.id.to_s, name: 'Custom',
          filters: { custom_field: [{ custom_field_name: 'Priority', selected_option_values: %w[High Nope] }] }
        }
      end

      it 'warns that only the matching values were saved' do
        expect(result[:structuredContent]['filters']).to eq(
          'customField' => [
            { 'customFieldId' => custom_field.to_gid.to_s, 'selectedOptionIds' => [high.to_gid.to_s] }
          ]
        )
        expect(result[:structuredContent]['filterWarnings']).to eq(
          [{ 'field' => 'customField',
             'message' => 'Some values matched nothing, so only the matching values were saved.' }]
        )
      end
    end

    context 'with a custom field filter that repeats an option in a different case' do
      let_it_be(:custom_field) { create(:custom_field, namespace: group, name: 'Priority') }
      let_it_be(:high) { create(:custom_field_select_option, custom_field: custom_field, value: 'High') }

      let(:params) do
        {
          group_id: group.id.to_s, name: 'Custom',
          filters: { custom_field: [{ custom_field_name: 'Priority', selected_option_values: %w[High high] }] }
        }
      end

      it 'saves the option without a filter warning' do
        expect(result[:structuredContent]['filters']).to eq(
          'customField' => [
            { 'customFieldId' => custom_field.to_gid.to_s, 'selectedOptionIds' => [high.to_gid.to_s] }
          ]
        )
        expect(result[:structuredContent]['filterWarnings']).to be_empty
      end
    end
  end
end
