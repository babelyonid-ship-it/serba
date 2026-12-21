# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::Items::BaseDestroyService, feature_category: :ai_catalog_curation do
  include Ai::Catalog::TestHelpers

  before do
    enable_ai_catalog
  end

  it_behaves_like described_class do
    let!(:item) { create(:ai_catalog_item, :public, project: project) }
    let(:not_found_error) { 'Agent or flow not found' }

    let(:expected_delete_event_properties) do
      {
        label: 'agent',
        item_type: 'custom_agent',
        item_version: item.latest_version.version,
        item_schema_version: 'v1',
        custom_item_id: item.id,
        tools: 'gitlab_blob_search',
        hard_deleted: 'false'
      }
    end
  end

  describe 'force hard deleting an item that groups have configured', :enable_admin_mode do
    include_context 'with scheduled triggers available'

    let_it_be(:admin) { create(:admin) }
    let_it_be(:project) { create(:project, :in_group) }
    let_it_be(:inheriting_group) { create(:group) }
    let_it_be(:project_in_other_group) { create(:project, :in_group) }

    let!(:item) { create(:ai_catalog_flow, :public, project: project) }
    let!(:inheritance_consumer) do
      create(:ai_catalog_item_consumer, :inheritance, group: inheriting_group, item: item)
    end

    let!(:project_consumer) do
      create(:ai_catalog_item_consumer, :child_item_consumer, item: item, project: project_in_other_group)
    end

    let(:group_consumer) { project_consumer.parent_item_consumer }
    let(:params) { { item: item, force_hard_delete: true } }

    subject(:execute_service) { described_class.new(project: project, current_user: admin, params: params).execute }

    it "removes each group consumer's service account from the group's projects, in spread out batches" do
      expect(Ai::Catalog::DeleteServiceAccountMembersFromHierarchyWorker).to receive(:bulk_perform_in)
        .with(
          1.second,
          match_array([
            [admin.id, inheritance_consumer.service_account_id, inheriting_group.id, { 'skip_authorization' => true }],
            [admin.id, group_consumer.service_account_id, group_consumer.group_id, { 'skip_authorization' => true }]
          ]),
          batch_size: 100,
          batch_delay: 30.seconds
        )

      expect(execute_service).to be_success
      expect(Ai::Catalog::ItemConsumer.for_item(item.id)).to be_empty
    end

    context 'when a project consumer has a trigger with an autonomous account' do
      let!(:trigger) do
        create(
          :ai_flow_trigger, :autonomous, project: project_in_other_group, ai_catalog_item_consumer: project_consumer
        )
      end

      it 'queues revoking the autonomous account after the commit' do
        expect(Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker).to receive(:bulk_perform_for)
          .with(admin.id, [[trigger.autonomous_service_account_id, project_in_other_group.id]])

        expect(execute_service).to be_success
        expect(Ai::FlowTrigger.id_in(trigger.id)).to be_empty
      end
    end

    it 'does not queue revoking autonomous accounts when there are none' do
      expect(Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker).not_to receive(:bulk_perform_for)

      expect(execute_service).to be_success
    end

    context 'when no group consumer has a service account' do
      before do
        Ai::Catalog::ItemConsumer.for_item(item.id).update_all(service_account_id: nil)
      end

      it 'does not queue the worker' do
        expect(Ai::Catalog::DeleteServiceAccountMembersFromHierarchyWorker).not_to receive(:bulk_perform_in)

        expect(execute_service).to be_success
      end
    end

    context 'when the hard delete fails' do
      before do
        allow(item).to receive(:destroy).and_raise(ActiveRecord::StatementInvalid)
      end

      it 'does not queue the workers' do
        create(
          :ai_flow_trigger, :autonomous, project: project_in_other_group, ai_catalog_item_consumer: project_consumer
        )

        expect(Ai::Catalog::DeleteServiceAccountMembersFromHierarchyWorker).not_to receive(:bulk_perform_in)
        expect(Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker).not_to receive(:bulk_perform_for)

        expect { execute_service }.to raise_error(ActiveRecord::StatementInvalid)
        expect(Ai::Catalog::ItemConsumer.for_item(item.id)).not_to be_empty
      end
    end
  end
end
