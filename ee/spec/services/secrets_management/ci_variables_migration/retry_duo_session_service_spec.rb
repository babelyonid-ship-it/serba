# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::RetryDuoSessionService, :gitlab_secrets_manager,
  :clean_gitlab_redis_shared_state, feature_category: :secrets_management do
  include ExclusiveLeaseHelpers

  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be(:run) { create(:secrets_manager_variable_migration_run, namespace: project.project_namespace) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let(:migrated) { [{ variable_key: 'API_KEY', secret_name: 'API_KEY' }] }
  let(:sessions) { SecretsManagement::CiVariablesMigration::DuoSessions.new(run) }
  let(:session_id) { sessions.all.first[:session_id] }
  let(:result) { ServiceResponse.success(payload: { workflow: workflow, branch: 'migrate-to-secrets-manager-1' }) }
  let(:start_service) do
    instance_double(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService, execute: result)
  end

  subject(:response) { described_class.new(project, user, session_id: session_id).execute }

  before do
    provision_project_secrets_manager(secrets_manager, user)
    stub_secrets_manager_entitlement
    sessions.add(ServiceResponse.error(message: 'Not enabled'), migrated: migrated, failed_keys: ['TOKEN'])
    allow(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new)
      .with(project, user, migrated: migrated, failed_keys: ['TOKEN']).and_return(start_service)
  end

  it 'starts the session again for the same secrets, in its place', :aggregate_failures do
    expect(response).to be_success
    expect(response.payload[:duo_session]).to include(session_id: session_id, workflow_id: workflow.id, error: nil)
    expect(sessions.all).to contain_exactly(a_hash_including(session_id: session_id, workflow_id: workflow.id))
  end

  context 'when the start fails again' do
    let(:result) { ServiceResponse.error(message: 'Still not enabled', reason: :flow_not_enabled) }

    it 'returns the error with the session, which keeps the new error', :aggregate_failures do
      expect(response).to have_attributes(error?: true, errors: ['Still not enabled'], reason: :flow_not_enabled)
      expect(response.payload[:duo_session]).to include(session_id: session_id, error: 'Still not enabled')
    end
  end

  context 'when the start raises' do
    let(:error) { StandardError.new('boom') }

    before do
      allow(start_service).to receive(:execute).and_raise(error)
    end

    it 'tracks the error and records the session as not started', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, project_id: project.id, run_id: run.id)

      expect(response).to be_error
      expect(sessions.all).to contain_exactly(a_hash_including(session_id: session_id,
        error: s_('SecretsManagerMigration|GitLab Duo could not start')))
    end
  end

  shared_examples 'not starting the session' do |message|
    it 'returns an error', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).not_to receive(:new)

      expect(response).to have_attributes(error?: true, errors: [a_string_including(message)], payload: {})
    end
  end

  context 'when the entitlement does not allow writes' do
    before do
      stub_secrets_manager_entitlement(state: :blocked)
    end

    it_behaves_like 'not starting the session', 'does not allow writes'
  end

  context 'when the session started' do
    before do
      sessions.replace(sessions.find(session_id),
        ServiceResponse.success(payload: { workflow: workflow, branch: 'migrate-1' }))
    end

    it_behaves_like 'not starting the session', 'did not start'
  end

  context 'when another request is starting the session again' do
    before do
      stub_exclusive_lease_taken(
        "secrets_management:ci_variables_migration:retry_duo_session:#{run.id}:#{session_id}",
        timeout: described_class::LEASE_TTL)
    end

    it_behaves_like 'not starting the session', 'already starting'
  end

  context 'when the session is gone' do
    let(:session_id) { 'gone' }

    it_behaves_like 'not starting the session', 'Refresh'
  end

  context 'when the project has no migration run' do
    before do
      session_id
      SecretsManagement::CiVariablesMigration::Run.id_in(run.id).delete_all
    end

    it_behaves_like 'not starting the session', 'Refresh'
  end
end
