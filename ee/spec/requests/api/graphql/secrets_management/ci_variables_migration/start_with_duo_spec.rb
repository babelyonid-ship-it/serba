# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Start a CI/CD variable migration that GitLab Duo follows up', :gitlab_secrets_manager,
  feature_category: :secrets_management do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:mutation_name) { :ci_variables_secrets_migration_start_with_duo }

  let(:current_user) { maintainer }

  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let(:variable) { create(:ci_variable, project: project, key: 'DB_PASSWORD', value: 'Summer2024Prod', masked: true) }

  let(:params) do
    { project_path: project.full_path,
      variables: [{ variable_id: variable.to_global_id.to_s, secret_name: 'PROD_DB_PASSWORD' }] }
  end

  let(:mutation) do
    graphql_mutation(mutation_name, params, <<~FIELDS)
      run { state waitingCount }
      errors
      errorReason
    FIELDS
  end

  let(:mutation_response) { graphql_mutation_response(mutation_name) }

  subject(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }

  before do
    stub_last_activity_update
    provision_project_secrets_manager(secrets_manager, maintainer)
  end

  it 'starts the run, and its job starts a GitLab Duo session once it finishes', :aggregate_failures do
    expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
      .with(kind_of(Integer), { 'update_job_references' => true })

    post_mutation

    expect(mutation_response).to include('run' => { 'state' => 'RUNNING', 'waitingCount' => 1 }, 'errors' => [])
  end

  context 'with items to retry' do
    let(:run) do
      create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: maintainer,
        state: :finished)
    end

    let(:item) { create(:secrets_manager_variable_migration_item, run: run, state: :failed) }
    let(:params) { { project_path: project.full_path, variables: [], retry_item_ids: [item.to_global_id.to_s] } }

    it 'starts a GitLab Duo session for the retried items' do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
        .with(run.id, { 'update_job_references' => true, 'session_item_ids' => [item.id] })

      post_mutation
    end
  end

  context 'when the user cannot manage CI/CD variables' do
    let(:current_user) { create(:user, developer_of: project) }

    it_behaves_like 'a mutation on an unauthorized resource'
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL',
    [:read_variable, :create_secret, :create_duo_workflow] do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end
end
