# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::ProjectReconciliationService, feature_category: :security_policy_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  # A fresh record per example: the organization caches its settings.
  let(:organization) { ::Organizations::Organization.find(project.organization_id) }
  let(:evaluation_error_handling) { Govern::PolicyEngine::EvaluationErrorHandling }

  include_context 'with the policy store experiment active'
  include_context 'with a stand-in policy engine'

  before do
    stub_feature_flags(policy_store_on_policy_platform: false)
    opt_organization_into_policy_store!(organization)
  end

  def execute(subject_project = project, trigger = 'project.after_create')
    described_class.new(project: ::Project.find(subject_project.id), trigger: trigger).execute
  end

  def create_organization_policy(trigger_type: 'project.after_create')
    create(:govern_policy, :without_namespace, organization: organization, trigger_type: trigger_type, mode: :enforce)
  end

  def evaluated_policy_ids
    policy_ids = []
    expect(engine).to have_received(:evaluate) { |args| policy_ids.concat(args[:policies].pluck(:id)) }
    policy_ids
  end

  def engine_id(id)
    format(Govern::PolicyEngine::GlazEngine::DERIVED_ID_FORMAT, id)
  end

  context 'with a project.after_create policy of the organization' do
    let!(:policy) { create_organization_policy }

    it 'evaluates the project as the organization admin bot and records the evaluation', :aggregate_failures do
      expect(execute.payload).to eq(evaluated: true)

      expect(engine).to have_received(:evaluate).with(hash_including(
        trigger: 'project.after_create',
        resource: end_with("/projects/#{project.id}"),
        principal: "users/#{Users::Internal.in_organization(organization.id).admin_bot.id}"
      )).once
      expect(Govern::PolicyEvaluation.for_projects(project.id).pluck(:govern_policy_id)).to contain_exactly(policy.id)
    end

    it 'evaluates only the policies of the given trigger' do
      transfer_policy = create_organization_policy(trigger_type: 'project.after_transfer')

      execute(project, 'project.after_transfer')

      expect(evaluated_policy_ids).to contain_exactly(engine_id(transfer_policy.id))
    end

    it 'evaluates a project in a user namespace against the organization policies' do
      personal_project = create(:project,
        namespace: create(:user, :with_namespace, organization: organization).namespace)

      execute(personal_project)

      expect(evaluated_policy_ids).to contain_exactly(engine_id(policy.id))
    end

    it 'logs the evaluation' do
      expect(Gitlab::AppJsonLogger).to receive(:info).with({
        Labkit::Fields::CLASS_NAME => described_class.name,
        'event' => 'govern_reconciliation_evaluation',
        'feature_category' => :security_policy_management,
        'trigger' => 'project.after_create',
        Labkit::Fields::GL_PROJECT_ID => project.id,
        'verdict' => :allow,
        'decisions_count' => 1
      })

      execute
    end

    it 'does not read the policies once the organization opts out', :aggregate_failures do
      ::Organizations::OrganizationSetting.for(organization.id).update!(policy_store_experiment_enabled: false)

      expect(Gitlab::PolicyStore).not_to receive(:list)
      expect(execute.payload).to eq(evaluated: false)
      expect(engine).not_to have_received(:evaluate)
    end

    it 'does nothing while the experiment is unavailable' do
      stub_application_setting(policy_store_experiment_enabled: false)
      execute

      stub_application_setting(policy_store_experiment_enabled: true)
      stub_licensed_features(security_orchestration_policies: false)
      execute

      stub_licensed_features(security_orchestration_policies: true)
      stub_feature_flags(security_policies_v2: false)
      execute

      expect(engine).not_to have_received(:evaluate)
    end

    describe 'failures' do
      it 'tracks an evaluation that raises, since a retry would fail the same way', :aggregate_failures do
        allow(engine).to receive(:evaluate).and_raise(StandardError, 'boom')

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(StandardError), trigger: 'project.after_create', subject_id: project.id)
        expect(execute.payload).to eq(evaluated: false)
      end

      it 'raises on an engine fault, so the caller retries' do
        allow(engine).to receive(:evaluate).and_raise(RuntimeError, 'connection refused')

        expect { execute }.to raise_error(evaluation_error_handling::EngineUnavailableError, 'connection refused')
      end

      it 'raises on a database fault without tracking it, so the caller retries' do
        allow(Gitlab::PolicyStore).to receive(:record_evaluation)
          .and_raise(ActiveRecord::QueryCanceled, 'statement timeout')

        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)
        expect { execute }.to raise_error(ActiveRecord::QueryCanceled)
      end

      it 'tracks a policy store failure and raises, so the caller retries', :aggregate_failures do
        allow(Gitlab::PolicyStore).to receive(:list).and_raise(Gitlab::PolicyStore::Error, 'store down')

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Gitlab::PolicyStore::Error), trigger: 'project.after_create', subject_id: project.id)
        expect { execute }.to raise_error(evaluation_error_handling::PolicyStoreUnavailableError, 'store down')
        expect(engine).not_to have_received(:evaluate)
      end

      it 'tracks an unexpected error while reading the policies and skips the engine', :aggregate_failures do
        allow(Gitlab::PolicyStore).to receive(:list).and_raise(NoMethodError, 'undefined method')

        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(an_instance_of(NoMethodError), anything)
        expect(execute.payload).to eq(evaluated: false)
        expect(engine).not_to have_received(:evaluate)
      end
    end
  end

  context 'with a project.after_create policy of the group' do
    let!(:group_policy) do
      create(:govern_policy, namespace: group, trigger_type: 'project.after_create', mode: :enforce)
    end

    it 'skips the engine until the top-level group opts in', :aggregate_failures do
      execute
      expect(engine).not_to have_received(:evaluate)

      opt_root_group_into_policy_store!(group)
      execute
      expect(evaluated_policy_ids).to contain_exactly(engine_id(group_policy.id))
    end

    it 'evaluates the group policy when only the group has opted in' do
      ::Organizations::OrganizationSetting.for(organization.id).update!(policy_store_experiment_enabled: false)
      opt_root_group_into_policy_store!(group)

      execute

      expect(evaluated_policy_ids).to contain_exactly(engine_id(group_policy.id))
    end

    it 'evaluates the group policy when the experiment is rolled out to the group only' do
      stub_feature_flags(security_policies_v2: group)
      opt_root_group_into_policy_store!(group)

      execute

      expect(evaluated_policy_ids).to contain_exactly(engine_id(group_policy.id))
    end

    it 'hands the engine only the organization policy while the group has not opted in' do
      organization_policy = create_organization_policy

      execute

      expect(evaluated_policy_ids).to contain_exactly(engine_id(organization_policy.id))
    end
  end

  it 'skips the engine when the organization only has policies on the other triggers' do
    create_organization_policy(trigger_type: 'project.before_settings_update')

    execute

    expect(engine).not_to have_received(:evaluate)
  end
end
