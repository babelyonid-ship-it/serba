# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::ItemConsumers::AuditInheritedEnablementWorker, feature_category: :ai_catalog_curation do
  let_it_be(:author) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:nested_subgroup) { create(:group, parent: subgroup) }

  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subgroup_project) { create(:project, group: subgroup) }
  let_it_be(:nested_project) { create(:project, group: nested_subgroup) }
  let_it_be(:other_project) { create(:project, :in_group) }

  let_it_be(:item) { create(:ai_catalog_flow) }

  let(:event_name) { "enable_ai_catalog_#{item.item_type}" }
  let(:created_at) { Time.current.iso8601(6) }
  let(:options) { { 'pinned_version' => '1.0.0', 'created_at' => created_at } }

  subject(:perform) { described_class.new.perform(author.id, group.id, item.id, event_name, options) }

  def audited_entity_ids
    AuditEventReader.where(entity_type: 'Project').map(&:project_id)
  end

  describe 'worker attributes' do
    it 'has the expected attributes', :aggregate_failures do
      expect(described_class.get_feature_category).to eq(:ai_catalog_curation)
      expect(described_class.get_least_restrictive_data_consistency).to eq(:delayed)
      expect(described_class.get_urgency).to eq(:low)
    end

    it 'is declared idempotent' do
      expect(described_class.idempotent?).to be(true)
    end
  end

  it 'writes one audit event per descendant project' do
    expect { perform }.to change { AuditEventReader.count }.by(3)

    expect(audited_entity_ids).to match_array([project.id, subgroup_project.id, nested_project.id])
  end

  it 'records the time of the change' do
    perform

    expect(AuditEventReader.where(entity_type: 'Project').map(&:created_at)).to all(eq(Time.zone.parse(created_at)))
  end

  context 'when the change has an IP address' do
    let(:author) { create(:user, current_sign_in_ip: '192.168.0.1') }
    let(:options) { super().merge('ip_address' => '10.0.0.1') }

    before do
      stub_licensed_features(admin_audit_log: true)
    end

    it 'records the IP address of the change, not the last sign-in IP of the author' do
      perform

      expect(AuditEventReader.where(entity_type: 'Project').map(&:ip_address).map(&:to_s)).to all(eq('10.0.0.1'))
    end
  end

  it 'writes each batch of projects with a single insert' do
    recorder = ActiveRecord::QueryRecorder.new { perform }

    expect(recorder.log.grep(/INSERT INTO "project_audit_events"/).size).to eq(1)
  end

  it 'does not write the events again when it runs again for the same change' do
    perform

    expect { described_class.new.perform(author.id, group.id, item.id, event_name, options) }
      .not_to change { AuditEventReader.count }
  end

  it 'still writes the events when same-time events exist under another event name' do
    described_class.new.perform(author.id, group.id, item.id, "disable_ai_catalog_#{item.item_type}", options)

    expect { perform }.to change { AuditEventReader.count }.by(3)
  end

  context 'when a job runs out of time' do
    before do
      stub_const("#{described_class}::BATCH_SIZE", 1)
      allow(Gitlab::Metrics::RuntimeLimiter).to receive(:new)
        .and_return(instance_double(Gitlab::Metrics::RuntimeLimiter, over_time?: true))
    end

    it 'requeues from the cursor and audits each project once' do
      expect(described_class).to receive(:perform_in).at_least(:once) do |_delay, *args|
        described_class.new.perform(*args)
      end

      perform

      expect(audited_entity_ids).to match_array([project.id, subgroup_project.id, nested_project.id])
    end
  end

  context 'when the cursor namespace no longer exists' do
    let(:options) do
      super().merge('cursor' => { 'current_id' => non_existing_record_id,
                                  'depth' => [group.id, non_existing_record_id] })
    end

    it 'starts over from the group' do
      perform

      expect(audited_entity_ids).to match_array([project.id, subgroup_project.id, nested_project.id])
    end
  end

  context 'when the cursor namespace is outside the group' do
    let(:options) do
      super().merge('cursor' => { 'current_id' => other_project.project_namespace_id,
                                  'depth' => [other_project.namespace_id, other_project.project_namespace_id] })
    end

    it 'starts over from the group' do
      perform

      expect(audited_entity_ids).to match_array([project.id, subgroup_project.id, nested_project.id])
    end
  end

  it 'does not audit projects outside the group hierarchy' do
    perform

    expect(audited_entity_ids).not_to include(other_project.id)
  end

  it 'records the author, target and inherited-from message', :aggregate_failures do
    perform

    audit_event = AuditEventReader.where(entity_type: 'Project', entity_id: nested_project.id).last

    expect(audit_event.author_id).to eq(author.id)
    expect(audit_event.target_details).to eq("#{item.name} (ID: #{item.id})")
    expect(audit_event.details).to include(
      custom_message: "Enabled AI flow for project inherited from group #{group.full_path}: " \
        'Pinned to version 1.0.0',
      event_name: event_name,
      target_type: 'Ai::Catalog::Item'
    )
  end

  context 'when the event is a disablement' do
    let(:event_name) { "disable_ai_catalog_#{item.item_type}" }
    let(:options) { { 'created_at' => created_at } }

    it 'writes the disablement message for each descendant project' do
      expect { perform }.to change { AuditEventReader.count }.by(3)

      audit_event = AuditEventReader.where(entity_type: 'Project', entity_id: project.id).last

      expect(audit_event.details).to include(
        custom_message: "Disabled AI flow for project inherited from group #{group.full_path}"
      )
    end
  end

  context 'when no pinned_version is given' do
    let(:options) { { 'created_at' => created_at } }

    it 'falls back to the latest version' do
      perform

      audit_event = AuditEventReader.where(entity_type: 'Project', entity_id: project.id).last

      expect(audit_event.details[:custom_message]).to end_with('Pinned to latest version')
    end
  end

  context 'when the group has no projects' do
    let_it_be(:empty_group) { create(:group) }

    subject(:perform) { described_class.new.perform(author.id, empty_group.id, item.id, event_name, options) }

    it 'writes no audit events' do
      expect { perform }.not_to change { AuditEventReader.count }
    end
  end

  context 'when the event name is not recognised' do
    let(:event_name) { 'some_unrelated_event' }

    it 'writes no audit events' do
      expect { perform }.not_to change { AuditEventReader.count }
    end
  end

  context 'when the item type has no audit message service' do
    before do
      allow(::Ai::Catalog::Items::BaseAuditEventMessageService).to receive(:for_item).and_return(nil)
    end

    it 'writes no audit events' do
      expect { perform }.not_to change { AuditEventReader.count }
    end
  end

  shared_examples 'does nothing' do
    it 'writes no audit events' do
      expect { perform }.not_to change { AuditEventReader.count }
    end
  end

  context 'when the author no longer exists' do
    subject(:perform) { described_class.new.perform(non_existing_record_id, group.id, item.id, event_name, options) }

    it_behaves_like 'does nothing'
  end

  context 'when the group no longer exists' do
    subject(:perform) { described_class.new.perform(author.id, non_existing_record_id, item.id, event_name, options) }

    it_behaves_like 'does nothing'
  end

  context 'when the item no longer exists' do
    subject(:perform) { described_class.new.perform(author.id, group.id, non_existing_record_id, event_name, options) }

    it_behaves_like 'does nothing'
  end
end
