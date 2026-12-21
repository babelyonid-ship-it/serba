# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::ItemConsumers::VariableAuditor, feature_category: :runner_execution do
  include Ai::Catalog::TestHelpers

  let_it_be(:maintainer) { create(:user) }
  let_it_be(:group) { create(:group, maintainers: maintainer) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:item) { create(:ai_catalog_flow, :public, project: create(:project, group: group)) }
  let_it_be_with_reload(:item_consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }
  let_it_be_with_reload(:existing) do
    create(:ai_catalog_item_consumer_variable, item_consumer: item_consumer, key: 'OLD', value: 'old-secret-1')
  end

  let(:params) { { variables_attributes: variables_attributes } }

  subject(:execute) { Ai::Catalog::ItemConsumers::UpdateService.new(item_consumer, maintainer, params).execute }

  before do
    enable_ai_catalog
    stub_licensed_features(audit_events: true, ai_catalog: true)
  end

  def variable_events
    AuditEventReader.all.select do |event|
      event.details[:event_name].to_s.start_with?('ai_catalog_item_consumer_variable_')
    end
  end

  def variable_event(name)
    variable_events.find { |event| event.details[:event_name] == name }
  end

  context 'when a variable is added' do
    let(:variables_attributes) { [{ key: 'NEW_TOKEN', value: 'new-secret-1', masked: true }] }

    it 'records a created event without the value', :aggregate_failures do
      execute

      expect(variable_events.size).to eq(1)
      event = variable_event('ai_catalog_item_consumer_variable_created')
      expect(event.target_details).to eq('NEW_TOKEN')
      expect(event.details).to include(
        custom_message: "Added variable NEW_TOKEN to #{item_consumer.item.name}",
        key: 'NEW_TOKEN',
        masked: true
      )
      expect(event.details.to_json).not_to include('new-secret-1')
    end

    context 'when the key has surrounding spaces' do
      let(:variables_attributes) { [{ key: ' NEW_TOKEN ', value: 'new-secret-1' }] }

      it 'records the stored key' do
        execute

        expect(variable_event('ai_catalog_item_consumer_variable_created').target_details).to eq('NEW_TOKEN')
      end
    end
  end

  context 'when a variable is renamed' do
    let(:variables_attributes) { [{ id: existing.id, key: 'RENAMED' }] }

    it 'records the old and the new key', :aggregate_failures do
      execute

      event = variable_event('ai_catalog_item_consumer_variable_updated')
      expect(event.details).to include(
        custom_message: "Changed key of variable OLD (renamed to RENAMED) in #{item_consumer.item.name}",
        key: 'OLD',
        new_key: 'RENAMED'
      )
    end
  end

  context 'when the key only differs by surrounding spaces' do
    let(:variables_attributes) { [{ id: existing.id, key: ' OLD ' }] }

    it 'records no variable event' do
      execute

      expect(variable_events).to be_empty
    end
  end

  context 'when a variable value is changed' do
    let(:variables_attributes) { [{ id: existing.id, value: 'rotated-secret-1' }] }

    it 'records an updated event that names the column, not the value', :aggregate_failures do
      execute

      event = variable_event('ai_catalog_item_consumer_variable_updated')
      expect(event.details).to include(custom_message: "Changed value of variable OLD in #{item_consumer.item.name}")
      expect(event.details.to_json).not_to include('rotated-secret-1', 'old-secret-1')
    end
  end

  context 'when a variable is made visible' do
    let(:variables_attributes) { [{ id: existing.id, masked: false, value: 'old-secret-1' }] }

    it 'records the masked change and the visibility after the change', :aggregate_failures do
      execute

      event = variable_event('ai_catalog_item_consumer_variable_updated')
      expect(event.details).to include(masked: false, changed: %w[value masked])
      expect(event.details.to_json).not_to include('old-secret-1')
    end
  end

  context 'when one request adds, changes and deletes variables' do
    let_it_be_with_reload(:other) do
      create(:ai_catalog_item_consumer_variable, item_consumer: item_consumer, key: 'OTHER', value: 'other-secret-1')
    end

    let(:variables_attributes) do
      [
        { key: 'ADDED', value: 'added-secret-1' },
        { id: existing.id, value: 'rotated-secret-1' },
        { id: other.id, _destroy: true }
      ]
    end

    it 'records one event for each variable' do
      execute

      expect(variable_events.map { |event| [event.details[:event_name], event.details[:key]] }).to contain_exactly(
        %w[ai_catalog_item_consumer_variable_created ADDED],
        %w[ai_catalog_item_consumer_variable_updated OLD],
        %w[ai_catalog_item_consumer_variable_deleted OTHER]
      )
    end
  end

  context 'when the item consumer belongs to a group' do
    let_it_be_with_reload(:group_consumer) do
      create(:ai_catalog_item_consumer, :parent_item_consumer, group: group, item: item)
    end

    let(:variables_attributes) { [{ key: 'GROUP_TOKEN', value: 'group-secret-1' }] }

    subject(:execute) { Ai::Catalog::ItemConsumers::UpdateService.new(group_consumer, maintainer, params).execute }

    it 'records no event, because the update is refused', :aggregate_failures do
      expect(execute).to be_error
      expect(variable_events).to be_empty
    end
  end

  context 'when a variable is deleted' do
    let(:variables_attributes) { [{ id: existing.id, _destroy: true }] }

    it 'records a deleted event' do
      execute

      expect(variable_event('ai_catalog_item_consumer_variable_deleted')).to be_present
    end
  end

  context 'when a new variable is sent with destroy' do
    let(:variables_attributes) { [{ key: 'NEVER_SAVED', value: 'new-secret-1', _destroy: true }] }

    it 'records no event, because nothing is stored', :aggregate_failures do
      execute

      expect(item_consumer.variables.find_by(key: 'NEVER_SAVED')).to be_nil
      expect(variable_events).to be_empty
    end
  end

  context 'when nothing about a variable changes' do
    let(:variables_attributes) { [{ id: existing.id, masked: existing.masked }] }

    it 'records no variable event' do
      execute

      expect(variable_events).to be_empty
    end
  end

  describe '#changes' do
    it 'reads the rows as they were when the auditor is built' do
      auditor = described_class.new(item_consumer, maintainer, [{ id: existing.id, _destroy: true }])
      existing.destroy!

      expect(auditor.changes).to contain_exactly(a_hash_including(action: :deleted, key: 'OLD'))
    end

    it 'strips surrounding spaces from a string key' do
      auditor = described_class.new(item_consumer, maintainer, [{ key: ' NEW_TOKEN ', value: 'new-secret-1' }])

      expect(auditor.changes).to contain_exactly(a_hash_including(action: :created, key: 'NEW_TOKEN'))
    end

    it 'keeps a key that is not a string as it is' do
      auditor = described_class.new(item_consumer, maintainer, [{ key: nil, value: 'new-secret-1' }])

      expect(auditor.changes).to contain_exactly(a_hash_including(action: :created, key: nil))
    end

    it 'skips a new variable that is marked for destruction' do
      auditor = described_class.new(item_consumer, maintainer, [{ key: 'NEVER_SAVED', _destroy: true }])

      expect(auditor.changes).to be_empty
    end

    it 'records a deleted change for an existing variable that is marked for destruction' do
      auditor = described_class.new(item_consumer, maintainer, [{ id: existing.id, _destroy: true }])

      expect(auditor.changes).to contain_exactly(a_hash_including(action: :deleted, key: 'OLD'))
    end
  end

  context 'when the update fails' do
    let(:variables_attributes) { [{ key: 'GITLAB_TOKEN', value: 'new-secret-1' }] }

    it 'records no event' do
      execute

      expect(variable_events).to be_empty
    end
  end
end
