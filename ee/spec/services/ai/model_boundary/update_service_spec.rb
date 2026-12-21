# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelBoundary::UpdateService, :enable_admin_mode, feature_category: :ai_abstraction_layer do
  include_context 'with an instance licensed to configure AI models'

  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: subgroup) }
  let_it_be(:user) { create(:admin) }

  let(:lists) do
    { excluded_developer_countries: [], blocked_families: [], blocked_providers: [], blocked_models: [] }
  end

  def execute(level, **overrides)
    described_class.new(level, user, **lists, **overrides).execute
  end

  before do
    stub_licensed_features(admin_audit_log: true, audit_events: true, self_hosted_models: true)
  end

  it 'saves every kind of block with the reason for each model' do
    result = execute(group,
      excluded_developer_countries: ['CN'], blocked_families: ['Claude'], blocked_providers: ['Bedrock'],
      blocked_models: [{ base_model: 'gpt_6_astra', reason: 'no_zdr' }])

    expect(result).to be_success
    expect(Ai::ModelBoundary.for_level(group)).to have_attributes(
      policy_version: 1, excluded_developer_countries: ['CN'], blocked_families: ['Claude'],
      blocked_providers: ['Bedrock'], blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }])
  end

  it 'refuses an instance save to an administrator who can only read the AI model settings' do
    stub_ability(user, :global, update_ai_feature_setting: false)

    result = execute(:instance, blocked_families: ['GPT'])

    expect(result).to be_error
    expect(result.reason).to eq(:forbidden)
    expect(Ai::ModelInstanceBoundary.count).to eq(0)
  end

  it 'saves the instance level' do
    allow(Ai::Setting).to receive(:for_current_or_default_organization)
      .and_return(Ai::Setting.new(organization: group.organization))

    expect(execute(:instance, blocked_families: ['GPT'])).to be_success
    expect(Ai::ModelBoundary.for_level(:instance)).to have_attributes(
      blocked_families: ['GPT'], policy_version: 1, organization_id: group.organization.id)
  end

  it 'counts a save that changes nothing' do
    2.times { execute(group, blocked_families: ['Claude']) }

    expect(Ai::ModelBoundary.for_level(group).policy_version).to eq(2)
  end

  it 'returns the validation errors and keeps the stored boundary when a save is invalid' do
    execute(group, blocked_families: ['Claude'])

    result = execute(group, excluded_developer_countries: ['CHN'])

    expect(result).to be_error
    expect(result.errors).to include(a_string_including('CHN'))
    expect(Ai::ModelBoundary.for_level(group)).to have_attributes(policy_version: 1, blocked_families: ['Claude'])
  end

  describe 'the audit event' do
    let(:empty_lists) do
      { 'excluded_developer_countries' => [], 'blocked_families' => [], 'blocked_providers' => [],
        'blocked_models' => [] }
    end

    def audit_events
      seen = AuditEventReader.maximum(:id) || 0
      yield
      AuditEventReader.all.select { |event| event.id > seen }
    end

    it 'writes one event on the group with the level, the lists before and after, and the policy version' do
      events = audit_events do
        execute(group, excluded_developer_countries: ['cn'], blocked_families: ['Claude'],
          blocked_models: [{ base_model: 'gpt_6_astra', reason: 'no_zdr' }])
      end

      expect(events.size).to eq(1)
      event = events.first
      expect(event).to have_attributes(
        event_name: 'model_governance_updated', entity_type: 'Group', entity_id: group.id, author_id: user.id,
        target_type: 'Ai::ModelBoundary', target_details: group.full_path,
        details: a_hash_including(
          boundary_level: group.full_path,
          before: empty_lists,
          after: {
            'excluded_developer_countries' => ['CN'], 'blocked_families' => ['Claude'], 'blocked_providers' => [],
            'blocked_models' => [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }]
          },
          policy_version: 1,
          custom_message: "Updated the Model governance settings of #{group.full_path} to policy version 1"))
      expect(event.details[:policy_version]).to be_an(Integer)
    end

    it 'records the lists the second save replaced as its before, and counts the version' do
      execute(group, blocked_families: ['Claude'])

      event = audit_events { execute(group, blocked_providers: ['Bedrock']) }.sole

      expect(event.details).to include(
        before: a_hash_including('blocked_families' => ['Claude'], 'blocked_providers' => []),
        after: a_hash_including('blocked_families' => [], 'blocked_providers' => ['Bedrock']),
        policy_version: 2)
    end

    it 'writes an event for a save that changes nothing' do
      execute(group, blocked_families: ['Claude'])

      event = audit_events { execute(group, blocked_families: ['Claude']) }.sole

      expect(event.details).to include(policy_version: 2)
      expect(event.details[:before]).to eq(event.details[:after])
    end

    it 'puts a subgroup save on the subgroup' do
      event = audit_events { execute(subgroup) }.sole

      expect(event).to have_attributes(entity_type: 'Group', entity_id: subgroup.id)
      expect(event.details).to include(boundary_level: subgroup.full_path)
    end

    it 'puts a project save on the project' do
      event = audit_events { execute(project) }.sole

      expect(event).to have_attributes(entity_type: 'Project', entity_id: project.id)
      expect(event.details).to include(boundary_level: project.full_path)
    end

    it 'puts an instance save on the instance and names it in the message' do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: group.organization))

      event = audit_events { execute(:instance) }.sole

      expect(event).to have_attributes(entity_type: 'Gitlab::Audit::InstanceScope')
      expect(event.details).to include(
        boundary_level: 'instance', policy_version: 1,
        custom_message: 'Updated the Model governance settings of the instance to policy version 1')
    end

    it 'writes no event when the save is invalid' do
      expect { execute(group, excluded_developer_countries: ['CHN']) }.not_to change { AuditEventReader.count }
    end
  end

  describe 'concurrent saves' do
    def lock_queries(&block)
      ActiveRecord::QueryRecorder.new(&block).log.grep(/FROM "ai_model_boundaries".*FOR UPDATE/)
    end

    it 'locks an existing row before it counts the save' do
      execute(group, blocked_families: ['Claude'])

      expect(lock_queries { execute(group, blocked_families: ['GPT']) }).not_to be_empty
      expect(Ai::ModelBoundary.for_level(group).policy_version).to eq(2)
    end

    it 'takes no lock on a first save' do
      expect(lock_queries { execute(group) }).to be_empty
    end

    context 'when another first save of the level commits first' do
      def stale_first_lookup(level, &prepare_stale_record)
        create(:ai_model_boundary, namespace: level, policy_version: 1, blocked_families: ['Claude'])
        calls = 0

        allow(Ai::ModelBoundary).to receive(:for_level).and_wrap_original do |original, *args|
          calls += 1
          next original.call(*args) if calls > 1

          Ai::ModelBoundary.new(namespace: level).tap(&prepare_stale_record)
        end
      end

      it 'retries once when the uniqueness validation sees the other row, and counts both saves' do
        stale_first_lookup(group) { |_record| nil }

        result = execute(group, blocked_families: ['GPT'])

        expect(result).to be_success
        expect(Ai::ModelBoundary.where(namespace: group).sole)
          .to have_attributes(policy_version: 2, blocked_families: ['GPT'])
        expect(AuditEventReader.count).to eq(1)
        expect(AuditEventReader.last.details).to include(
          before: a_hash_including('blocked_families' => ['Claude']), policy_version: 2)
      end

      it 'retries once when the insert hits the unique index, and counts both saves' do
        stale_first_lookup(group) { |record| allow(record).to receive(:valid?).and_return(true) }

        result = execute(group, blocked_families: ['GPT'])

        expect(result).to be_success
        expect(Ai::ModelBoundary.where(namespace: group).sole)
          .to have_attributes(policy_version: 2, blocked_families: ['GPT'])
        expect(AuditEventReader.count).to eq(1)
        expect(AuditEventReader.last.details).to include(
          before: a_hash_including('blocked_families' => ['Claude']), policy_version: 2)
      end
    end

    it 'raises the error when the retry hits the unique index again' do
      allow(Ai::ModelBoundary).to receive(:for_level).and_raise(ActiveRecord::RecordNotUnique)

      expect { execute(group) }.to raise_error(ActiveRecord::RecordNotUnique)
      expect(Ai::ModelBoundary).to have_received(:for_level).twice
    end

    it 'does not retry an unrelated error, and writes no event when the save is rolled back' do
      allow(Ai::ModelBoundary).to receive(:for_level).and_raise(ActiveRecord::StatementInvalid)

      expect { execute(group) }.to raise_error(ActiveRecord::StatementInvalid)
      expect(Ai::ModelBoundary).to have_received(:for_level).once
      expect(AuditEventReader.count).to eq(0)
    end
  end

  context 'when the user may not save the level' do
    let_it_be(:developer) { create(:user, developer_of: group) }

    it 'refuses at every level and writes nothing' do
      [group, subgroup, project, :instance].each do |level|
        result = described_class.new(level, developer, **lists, blocked_families: ['Claude']).execute

        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
      end

      expect(Ai::ModelBoundary.count).to eq(0)
      expect(Ai::ModelInstanceBoundary.count).to eq(0)
    end
  end
end
