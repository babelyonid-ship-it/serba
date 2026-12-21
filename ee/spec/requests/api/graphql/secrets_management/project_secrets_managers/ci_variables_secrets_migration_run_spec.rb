# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'projectSecretsManager.ciVariablesSecretsMigrationRun', feature_category: :secrets_management do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:secrets_manager) { create(:project_secrets_manager, :active, project: project) }

  let(:current_user) { maintainer }

  let(:fields) do
    <<~GRAPHQL
      state
      waitingCount
      createdCount
      failedCount
      items {
        nodes { state variableKey variableType environment secretName branch failureReason }
      }
    GRAPHQL
  end

  let(:query) do
    graphql_query_for(:project_secrets_manager, { project_path: project.full_path },
      query_graphql_field(:ci_variables_secrets_migration_run, {}, fields))
  end

  let(:migration_run) { graphql_data_at(:project_secrets_manager, :ci_variables_secrets_migration_run) }

  before do
    stub_licensed_features(native_secrets_management: true)
    enroll_instance_in_secrets_manager
    stub_secrets_manager_entitlement(state: :paid)
  end

  def create_run(**attributes)
    create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, state: :running,
      **attributes)
  end

  def create_item(run, **attributes)
    create(:secrets_manager_variable_migration_item, run: run, **attributes)
  end

  context 'with a run' do
    let!(:run) { create_run }

    before do
      %i[created failed failed waiting creating].each { |state| create_item(run, state: state) }
    end

    it 'returns the state and the counts', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(graphql_errors).to be_nil
      expect(migration_run).to include('state' => 'RUNNING', 'waitingCount' => 2, 'createdCount' => 1,
        'failedCount' => 2)
    end

    context 'with a GitLab Duo session', :clean_gitlab_redis_shared_state do
      let(:fields) { 'duoSessions { error errorReason secretNames workflowId status mergeRequest { iid } }' }

      before do
        add_session_that_did_not_start(:flow_not_enabled)
      end

      it 'returns the session' do
        post_graphql(query, current_user: current_user)

        expect(migration_run['duoSessions']).to contain_exactly('error' => 'Not enabled',
          'errorReason' => 'FLOW_NOT_ENABLED', 'secretNames' => ['API_KEY'], 'workflowId' => nil, 'status' => nil,
          'mergeRequest' => nil)
      end

      it 'returns START_FAILED for a reason without a value of its own' do
        add_session_that_did_not_start(:forbidden)

        post_graphql(query, current_user: current_user)

        expect(migration_run['duoSessions'].pluck('errorReason')).to contain_exactly('FLOW_NOT_ENABLED', 'START_FAILED')
      end

      it 'does not run a query per session' do
        add_started_session
        control = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: current_user) }

        add_started_session
        other_maintainer = create(:user, maintainer_of: project)

        expect { post_graphql(query, current_user: other_maintainer) }.not_to exceed_query_limit(control)
        expect(migration_run['duoSessions'].filter_map { |session| session['mergeRequest'] }.size).to eq(2)
      end

      def add_session_that_did_not_start(reason)
        SecretsManagement::CiVariablesMigration::DuoSessions.new(run).add(
          ServiceResponse.error(message: 'Not enabled', reason: reason),
          migrated: [{ variable_key: 'API_KEY', secret_name: 'API_KEY' }], failed_keys: [])
      end

      def add_started_session
        branch = "migrate-to-secrets-manager-#{SecureRandom.hex(4)}"
        create(:merge_request, source_project: project, target_project: project, source_branch: branch)
        workflow = create(:duo_workflows_workflow, project: project)

        SecretsManagement::CiVariablesMigration::DuoSessions.new(run).add(
          ServiceResponse.success(payload: { workflow: workflow, branch: branch }),
          migrated: [{ variable_key: 'API_KEY', secret_name: 'API_KEY' }], failed_keys: [])
      end
    end

    it 'does not run a query per item' do
      control = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: current_user) }

      create_item(run, state: :failed, failure_reason: :create_failed)
      create_item(run, state: :created)

      other_maintainer = create(:user, maintainer_of: project)

      expect { post_graphql(query, current_user: other_maintainer) }.not_to exceed_query_limit(control)
    end

    it 'does not call OpenBao' do
      expect(SecretsManagement::SecretsManagerClient).not_to receive(:new)

      post_graphql(query, current_user: current_user)
    end

    context 'when the run has made no progress for too long' do
      before do
        run.update!(updated_at: (SecretsManagement::CiVariablesMigration::Run::STALE_AFTER + 1.second).ago)
      end

      it 'reads as interrupted' do
        post_graphql(query, current_user: current_user)

        expect(migration_run['state']).to eq('INTERRUPTED')
      end
    end

    context 'when the user cannot manage CI/CD variables' do
      let(:current_user) { developer }

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(migration_run).to be_nil
      end
    end

    context 'when the project is archived' do
      before do
        project.update!(archived: true)
      end

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(migration_run).to be_nil
      end
    end

    context 'when the entitlement does not allow creating secrets' do
      before do
        stub_secrets_manager_entitlement(state: :blocked, blocked_reason: :trial_expired)
      end

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(migration_run).to be_nil
      end
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(secrets_manager_ci_variables_migration_phase1: false)
      end

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(migration_run).to be_nil
      end
    end

    context 'with a granular personal access token' do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

      it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_secrets_manager, :read_variable]

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_secrets_manager do
        let(:parent_data_path) { %i[project_secrets_manager] }
        let(:field_data_path) { %i[project_secrets_manager ci_variables_secrets_migration_run] }
      end
    end
  end

  context 'with a finished run whose secrets were all created' do
    let!(:run) { create_run(state: :finished) }

    before do
      create_item(run, state: :created)
    end

    it 'counts zero for the states without items' do
      post_graphql(query, current_user: current_user)

      expect(migration_run).to include('state' => 'FINISHED', 'waitingCount' => 0, 'createdCount' => 1,
        'failedCount' => 0)
    end
  end

  context 'with items in several states' do
    let!(:run) { create_run }

    it 'lists the items in order' do
      create_item(run, variable_key: 'DB_PASSWORD', state: :created, variable_environment_scope: 'production',
        variable_type: :file)
      create_item(run, variable_key: 'API_TOKEN', state: :failed, failure_reason: :openbao_unavailable)
      create_item(run, variable_key: 'DEPLOY_KEY', state: :failed, failure_reason: :variable_changed)

      post_graphql(query, current_user: current_user)

      expect(migration_run.dig('items', 'nodes')).to eq([
        { 'state' => 'CREATED', 'variableKey' => 'DB_PASSWORD', 'variableType' => 'FILE', 'environment' => 'production',
          'secretName' => 'DB_PASSWORD', 'branch' => '*', 'failureReason' => nil },
        { 'state' => 'FAILED', 'variableKey' => 'API_TOKEN', 'variableType' => 'ENV_VAR', 'environment' => '*',
          'secretName' => 'API_TOKEN', 'branch' => '*', 'failureReason' => 'OPENBAO_UNAVAILABLE' },
        { 'state' => 'FAILED', 'variableKey' => 'DEPLOY_KEY', 'variableType' => 'ENV_VAR', 'environment' => '*',
          'secretName' => 'DEPLOY_KEY', 'branch' => '*', 'failureReason' => 'VARIABLE_CHANGED' }
      ])
    end
  end

  context 'when selecting the item ID and update time' do
    let!(:run) { create_run }
    let(:fields) { 'items { nodes { id updatedAt } }' }

    it 'returns them for each item', :freeze_time do
      item = create_item(run, state: :created, updated_at: 1.hour.ago)

      post_graphql(query, current_user: current_user)

      expect(migration_run.dig('items', 'nodes')).to eq([
        { 'id' => item.to_global_id.to_s, 'updatedAt' => 1.hour.ago.iso8601 }
      ])
    end
  end

  context 'without a run' do
    it 'returns null' do
      post_graphql(query, current_user: current_user)

      expect(migration_run).to be_nil
    end
  end
end
