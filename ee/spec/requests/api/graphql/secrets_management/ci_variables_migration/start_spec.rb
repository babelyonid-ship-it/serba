# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Start a CI/CD variable migration', :gitlab_secrets_manager, feature_category: :secrets_management do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:mutation_name) { :ci_variables_secrets_migration_start }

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
      reason
    FIELDS
  end

  let(:mutation_response) { graphql_mutation_response(mutation_name) }

  subject(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }

  before do
    stub_last_activity_update
    provision_project_secrets_manager(secrets_manager, maintainer)
  end

  it 'starts the run and queues its worker', :aggregate_failures do
    expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)

    post_mutation

    expect(mutation_response).to include('run' => { 'state' => 'RUNNING', 'waitingCount' => 1 }, 'errors' => [])
    expect(SecretsManagement::CiVariablesMigration::Item.sole.secret_name).to eq('PROD_DB_PASSWORD')
  end

  context 'when the user chooses a branch' do
    let(:params) do
      {
        project_path: project.full_path,
        variables: [{ variable_id: variable.to_global_id.to_s, secret_name: 'PROD_DB_PASSWORD', branch: 'production' }]
      }
    end

    before do
      create(:protected_branch, project: project, name: 'production')
    end

    it 'limits the secret to that branch' do
      post_mutation

      expect(SecretsManagement::CiVariablesMigration::Item.sole.secret_branch).to eq('production')
    end
  end

  context 'with items to retry' do
    let(:run) do
      create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: maintainer,
        state: :finished)
    end

    let(:item) { create(:secrets_manager_variable_migration_item, run: run, state: :failed) }
    let(:params) { { project_path: project.full_path, variables: [], retry_item_ids: [item.to_global_id.to_s] } }

    it 'creates their secrets again in the same run', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
        .with(run.id, { 'update_job_references' => false, 'session_item_ids' => [item.id] })

      post_mutation

      expect(mutation_response).to include('run' => { 'state' => 'RUNNING', 'waitingCount' => 1 }, 'errors' => [])
    end

    context 'with a null list' do
      let(:params) { super().merge(retry_item_ids: nil) }

      it 'returns an error' do
        post_mutation

        expect(graphql_errors).to include(a_hash_including('message' => a_string_including("can't be null")))
      end
    end

    context 'with variables too' do
      let(:params) { super().merge(variables: [{ variable_id: variable.to_global_id.to_s, secret_name: 'NAME' }]) }

      it 'returns an error' do
        post_mutation

        expect(graphql_errors).to include(a_hash_including('message' => 'Use an empty `variables` to retry items'))
      end
    end
  end

  context 'when a variable can no longer migrate' do
    before do
      variable.update!(environment_scope: 'review/*')
    end

    it 'returns the error and starts nothing', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).not_to receive(:perform_async)

      post_mutation

      expect(mutation_response).to include('run' => nil, 'errors' => [a_string_including('Refresh and try again')],
        'errorReason' => 'INVALID_VARIABLES')
    end
  end

  context 'when start fails for a reason without an error code' do
    before do
      allow_next_instance_of(SecretsManagement::CiVariablesMigration::StartService) do |service|
        allow(service).to receive(:execute)
          .and_return(ServiceResponse.error(message: 'Listing failed', reason: :unknown))
      end
    end

    it 'returns the error with a null error reason' do
      post_mutation

      expect(mutation_response).to include('run' => nil, 'errors' => ['Listing failed'], 'errorReason' => nil)
    end
  end

  context 'when the user cannot manage CI/CD variables' do
    let(:current_user) { create(:user, developer_of: project) }

    it_behaves_like 'a mutation on an unauthorized resource'
  end

  context 'when the user is anonymous' do
    let(:current_user) { nil }

    it_behaves_like 'a mutation on an unauthorized resource'
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(secrets_manager_ci_variables_migration_phase1: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'when the project is archived, which blocks read_variable before the active-namespace check' do
    before do
      project.update!(archived: true)
    end

    it_behaves_like 'a mutation on an unauthorized resource'
  end

  it_behaves_like 'a secrets manager mutation blocked on entitlement' do
    let(:payload_key) { 'run' }
    let(:service_class) { SecretsManagement::CiVariablesMigration::StartService }
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_variable, :create_secret] do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end
end
