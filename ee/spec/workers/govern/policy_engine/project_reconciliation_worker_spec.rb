# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::ProjectReconciliationWorker, feature_category: :security_policy_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:organization) { ::Organizations::Organization.find(project.organization_id) }

  let(:created_event) do
    Projects::ProjectCreatedEvent.new(data: {
      project_id: project.id, namespace_id: group.id, root_namespace_id: group.id
    })
  end

  let(:transferred_event) do
    Projects::ProjectTransferedEvent.new(data: {
      project_id: project.id,
      old_namespace_id: group.id, old_root_namespace_id: group.id,
      new_namespace_id: group.id, new_root_namespace_id: group.id
    })
  end

  subject(:worker) { described_class.new }

  include_context 'with the policy store experiment active'
  include_context 'with a stand-in policy engine'

  before do
    stub_feature_flags(policy_store_on_policy_platform: false)
    opt_organization_into_policy_store!(organization)

    %w[project.after_create project.after_transfer].each do |trigger_type|
      create(:govern_policy, :without_namespace, organization: organization, trigger_type: trigger_type,
        mode: :enforce)
    end
  end

  describe 'the lifecycle subscriptions' do
    let(:conditions) do
      [Projects::ProjectCreatedEvent, Projects::ProjectTransferedEvent].map do |event_class|
        Gitlab::EventStore.instance.subscriptions[event_class].find { |s| s.worker == described_class }&.condition
      end
    end

    def consumed
      conditions.map { |condition| condition.call(created_event) }
    end

    it 'exist for both events and consume them only while the experiment and the feature flag are on',
      :aggregate_failures do
      expect(conditions).to all(be_present)
      expect(consumed).to all(be(true))

      stub_feature_flags(policy_store_project_reconciliation: false)
      expect(consumed).to all(be(false))

      stub_feature_flags(policy_store_project_reconciliation: true)
      stub_application_setting(policy_store_experiment_enabled: false)
      expect(consumed).to all(be(false))
    end
  end

  it_behaves_like 'subscribes to event' do
    let(:event) { created_event }
  end

  it 'evaluates a created project on the project.after_create trigger' do
    worker.handle_event(created_event)

    expect(engine).to have_received(:evaluate).with(hash_including(
      trigger: 'project.after_create', resource: end_with("/projects/#{project.id}")
    )).once
  end

  it 'evaluates a transferred project on the project.after_transfer trigger' do
    worker.handle_event(transferred_event)

    expect(engine).to have_received(:evaluate).with(hash_including(
      trigger: 'project.after_transfer', resource: end_with("/projects/#{project.id}")
    )).once
  end

  it 'does nothing for a queued job once the feature flag is off' do
    stub_feature_flags(policy_store_project_reconciliation: false)

    worker.handle_event(created_event)

    expect(engine).not_to have_received(:evaluate)
  end

  it 'does nothing when the project is gone' do
    worker.handle_event(Projects::ProjectCreatedEvent.new(data: {
      project_id: non_existing_record_id, namespace_id: group.id, root_namespace_id: group.id
    }))

    expect(engine).not_to have_received(:evaluate)
  end
end
