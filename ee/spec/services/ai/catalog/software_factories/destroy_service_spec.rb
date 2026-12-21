# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::SoftwareFactories::DestroyService, :aggregate_failures, feature_category: :dap_triggers do
  include Ai::Catalog::TestHelpers
  include ExclusiveLeaseHelpers

  let_it_be(:maintainer) { create(:user) }
  let_it_be(:developer) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group, maintainers: maintainer, developers: developer) }

  let!(:item) { create(:ai_catalog_software_factory, :with_released_version, project: project) }
  let(:current_user) { maintainer }
  let(:params) { { item: item } }

  subject(:execute) { described_class.new(project: project, current_user: current_user, params: params).execute }

  before do
    enable_ai_catalog
  end

  it 'soft deletes the factory and keeps its versions, even when no project enabled it' do
    expect { execute }.to not_change { Ai::Catalog::Item.count }.and not_change { Ai::Catalog::ItemVersion.count }

    expect(execute).to be_success
    expect(item.reload).to be_deleted
  end

  it 'records the delete with the factory audit event' do
    expect { execute }.to change { AuditEventReader.count }.by(1)

    expect(AuditEventReader.last.details).to include(
      event_name: 'delete_ai_catalog_software_factory',
      custom_message: 'Deleted AI Software Factory'
    )
  end

  it 'triggers delete_ai_catalog_item', :clean_gitlab_redis_shared_state do
    expect { execute }.to trigger_internal_events('delete_ai_catalog_item').with(
      user: current_user,
      project: project,
      additional_properties: {
        label: 'software_factory',
        item_type: 'software_factory',
        item_version: item.latest_version.version,
        custom_item_id: item.id,
        hard_deleted: 'false'
      }
    )
  end

  context 'when the project and another project enabled the factory' do
    let_it_be(:other_project) { create(:project) }
    let!(:owner_consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }
    let!(:other_consumer) do
      build(:ai_catalog_item_consumer, project: other_project, item: item).tap { |c| c.save!(validate: false) }
    end

    it 'turns it off in the project only and soft deletes it' do
      execute

      expect(item.reload).to be_deleted
      expect(Ai::Catalog::ItemConsumer.exists?(owner_consumer.id)).to be(false)
      expect(Ai::Catalog::ItemConsumer.exists?(other_consumer.id)).to be(true)
    end

    context 'when the caller holds the writer lease' do
      subject(:execute) do
        described_class.new(project: project, current_user: current_user, params: params, lease_held: true).execute
      end

      before do
        stub_exclusive_lease_taken(Ai::DapFactory::WriterLease.key(project),
          timeout: Ai::DapFactory::WriterLease::LEASE_TTL)
      end

      it 'turns it off without taking the lease again' do
        expect(execute).to be_success
        expect(Ai::Catalog::ItemConsumer.exists?(owner_consumer.id)).to be(false)
      end
    end

    context 'when the soft delete fails' do
      before do
        allow(item).to receive(:soft_delete) do
          item.errors.add(:base, 'Item cannot be deleted')
          false
        end
      end

      it 'returns the errors and sends no delete audit event' do
        expect(execute).to be_error
        expect(execute.errors).to contain_exactly('Item cannot be deleted')
        expect(AuditEventReader.all.map { |event| event.details[:event_name] })
          .not_to include('delete_ai_catalog_software_factory')
      end
    end
  end

  context 'when the user cannot delete the factory' do
    let(:current_user) { developer }

    it 'deletes nothing' do
      expect(execute).to be_error
      expect(execute.errors).to contain_exactly('You have insufficient permissions')
      expect(item.reload).not_to be_deleted
    end
  end

  context 'when the item is not a Software Factory' do
    let!(:item) { create(:ai_catalog_flow, project: project) }

    it 'returns not found' do
      expect(execute).to be_error
      expect(execute.errors).to contain_exactly('Software Factory not found')
      expect(item.reload).not_to be_deleted
    end
  end
end
