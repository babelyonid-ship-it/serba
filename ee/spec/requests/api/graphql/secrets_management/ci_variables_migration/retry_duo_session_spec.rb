# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Start a GitLab Duo session of a CI/CD variable migration again', :gitlab_secrets_manager,
  :clean_gitlab_redis_shared_state, feature_category: :secrets_management do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:run) { create(:secrets_manager_variable_migration_run, namespace: project.project_namespace) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: maintainer) }

  let(:current_user) { maintainer }
  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let(:migrated) { [{ variable_key: 'API_KEY', secret_name: 'API_KEY' }] }
  let(:sessions) { SecretsManagement::CiVariablesMigration::DuoSessions.new(run) }
  let(:session_id) { sessions.all.first[:session_id] }
  let(:mutation) do
    graphql_mutation(:ci_variables_secrets_migration_retry_duo_session,
      { project_path: project.full_path, session_id: session_id }, 'duoSession { workflowId error } errors')
  end

  let(:mutation_response) { graphql_mutation_response(:ci_variables_secrets_migration_retry_duo_session) }

  before do
    stub_last_activity_update
    # The policy for starting a session depends on the Duo Agent Platform setup, which the service is stubbed out of.
    stub_ability(maintainer, project, create_duo_workflow: true)
    provision_project_secrets_manager(secrets_manager, maintainer)
    sessions.add(ServiceResponse.error(message: 'Not enabled'), migrated: migrated, failed_keys: ['TOKEN'])
    allow(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new)
      .with(project, maintainer, migrated: migrated, failed_keys: ['TOKEN'])
      .and_return(instance_double(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService,
        execute: ServiceResponse.success(payload: { workflow: workflow, branch: 'migrate-to-secrets-manager-1' })))
  end

  it 'starts the session again for the same secrets, in its place', :aggregate_failures do
    post_graphql_mutation(mutation, current_user: current_user)

    expect(mutation_response).to eq('duoSession' => { 'workflowId' => workflow.to_global_id.to_s, 'error' => nil },
      'errors' => [])
    expect(sessions.all).to contain_exactly(a_hash_including(session_id: session_id, workflow_id: workflow.id))
  end

  context 'when the start fails again' do
    before do
      allow(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new)
        .and_return(instance_double(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService,
          execute: ServiceResponse.error(message: 'Still not enabled')))
    end

    it 'returns the session with its error, and the errors' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_response).to eq('duoSession' => { 'workflowId' => nil, 'error' => 'Still not enabled' },
        'errors' => ['Still not enabled'])
    end
  end

  context 'when the user cannot manage CI/CD variables' do
    let(:current_user) { create(:user, developer_of: project) }

    it_behaves_like 'a mutation on an unauthorized resource' do
      let(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }
    end
  end

  context 'when the user cannot use GitLab Duo in the project' do
    before do
      stub_ability(maintainer, project, create_duo_workflow: false)
    end

    it_behaves_like 'a mutation on an unauthorized resource' do
      let(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL',
    [:read_variable, :create_secret, :create_duo_workflow] do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(secrets_manager_ci_variables_migration_phase1: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error' do
      let(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }
    end
  end
end
