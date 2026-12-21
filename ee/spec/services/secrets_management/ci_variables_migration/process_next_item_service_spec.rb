# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::ProcessNextItemService, :gitlab_secrets_manager, :freeze_time,
  feature_category: :secrets_management do
  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, group: group) }

  let(:user) { create(:user, maintainer_of: project) }
  let!(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let!(:variable) do
    create(:ci_variable, project: project, key: 'API_TOKEN', value: 'the-variable-value',
      environment_scope: 'production')
  end

  let!(:run) { create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: user) }
  let!(:item) { create_item(variable) }
  let(:paid_entitlement) { SecretsManagement::Entitlement.new(state: :paid) }

  subject(:response) { described_class.new(run).execute }

  before do
    provision_project_secrets_manager(secrets_manager, user)
    stub_secrets_manager_entitlement
    allow(SecretsManagement::Entitlement).to receive(:for!).and_return(paid_entitlement)
  end

  after do
    cancel_exclusive_project_secret_operation_lease(project)
  end

  def create_item(variable, **attributes)
    create(:secrets_manager_variable_migration_item, run: run, variable_id: variable.id,
      variable_key: variable.key, variable_environment_scope: variable.environment_scope, **attributes)
  end

  shared_examples 'ending the run' do |reason|
    it "fails the remaining items with #{reason} and finishes the run", :aggregate_failures do
      expect(response.payload).to eq(item_id: nil, more_items: false)
      expect(item.reload).to have_attributes(state: 'failed', failure_reason: reason.to_s)
      expect(run.reload).to be_finished
    end
  end

  shared_examples 'failing the item' do |reason|
    it "fails the item with #{reason} and finishes the run", :aggregate_failures do
      expect(response.payload).to eq(item_id: item.id, more_items: false)
      expect(item.reload).to have_attributes(state: 'failed', failure_reason: reason.to_s)
      expect(run.reload).to be_finished
    end
  end

  it 'creates the secret from the variable and finishes the run', :aggregate_failures do
    expect(response.payload).to eq(item_id: item.id, more_items: false)
    expect(item.reload).to be_created
    expect(run.reload).to be_finished

    path = [secrets_manager.full_project_namespace_path, secrets_manager.ci_secrets_mount_path,
      secrets_manager.ci_data_path('API_TOKEN')]
    expect_kv_secret_to_have_value(*path, 'the-variable-value')
    expect_kv_secret_to_have_custom_metadata(*path,
      'description' => 'API_TOKEN', 'environment' => 'production', 'branch' => '*',
      'migrated_from_variable_id' => variable.id.to_s)
  end

  context 'when GitLab Duo updates the jobs', :clean_gitlab_redis_shared_state do
    let(:other_variable) { create(:ci_variable, project: project, key: 'OTHER_TOKEN') }
    let!(:failed_item) { create_item(other_variable, state: :failed, failure_reason: :secret_exists) }
    let(:session_item_ids) { nil }
    let(:duo_result) { ServiceResponse.error(message: 'Not enabled') }
    let(:duo_service) do
      instance_double(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService, execute: duo_result)
    end

    subject(:response) do
      described_class.new(run, update_job_references: true, session_item_ids: session_item_ids).execute
    end

    before do
      allow(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new).and_return(duo_service)
    end

    it 'starts a session for the run once it finishes, and keeps it', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new).with(project, user,
        migrated: [{ variable_key: 'API_TOKEN', secret_name: item.secret_name }], failed_keys: ['OTHER_TOKEN'])
        .and_return(duo_service)

      response

      expect(SecretsManagement::CiVariablesMigration::DuoSessions.new(run).all)
        .to contain_exactly(a_hash_including(error: 'Not enabled'))
    end

    context 'when starting the session raises' do
      let(:error) { StandardError.new('Gitaly is unavailable') }

      before do
        allow(duo_service).to receive(:execute).and_raise(error)
      end

      it 'tracks the error and keeps the session as not started, so it can start again', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, project_id: project.id, run_id: run.id)

        response

        expect(SecretsManagement::CiVariablesMigration::DuoSessions.new(run).all)
          .to contain_exactly(a_hash_including(
            error: s_('SecretsManagerMigration|GitLab Duo could not start'), failed_keys: ['OTHER_TOKEN']
          ))
      end
    end

    context 'with retried items' do
      let(:session_item_ids) { [item.id] }

      it 'gives the session only the retried items' do
        expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new)
          .with(project, user, migrated: [a_hash_including(variable_key: 'API_TOKEN')], failed_keys: [])
          .and_return(duo_service)

        response
      end

      context 'when the run has another item of a retried variable' do
        let(:staging_variable) do
          create(:ci_variable, project: project, key: 'API_TOKEN', environment_scope: 'staging')
        end

        let!(:staging_item) { create_item(staging_variable, state: :created, secret_name: 'API_TOKEN_STAGING') }

        it 'also gives the session that item, so the variable stays out of the merge request' do
          expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).to receive(:new)
            .with(project, user, failed_keys: [], migrated: contain_exactly(
              a_hash_including(variable_key: 'API_TOKEN', secret_name: item.secret_name),
              a_hash_including(variable_key: 'API_TOKEN', secret_name: 'API_TOKEN_STAGING')
            ))
            .and_return(duo_service)

          response
        end
      end
    end

    context 'when the run can no longer go on' do
      let!(:created_item) { create_item(other_variable, state: :created, secret_name: 'OTHER_TOKEN_2') }

      shared_examples 'keeping a session that did not start' do |error|
        it 'keeps a session for the secrets created before the run closed', :aggregate_failures do
          response

          expect(run.reload).to be_finished
          expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).not_to have_received(:new)
          expect(SecretsManagement::CiVariablesMigration::DuoSessions.new(run).all)
            .to contain_exactly(a_hash_including(error: error,
              migrated: [{ variable_key: 'OTHER_TOKEN', secret_name: created_item.secret_name }]))
        end
      end

      context 'when the user is blocked' do
        before do
          user.block!
        end

        it_behaves_like 'keeping a session that did not start',
          'You are not allowed to migrate CI/CD variables to secrets'
      end

      context 'when the entitlement blocks writes' do
        before do
          stub_secrets_manager_entitlement(state: :blocked)
          allow(SecretsManagement::Entitlement).to receive(:for!)
            .and_return(SecretsManagement::Entitlement.new(state: :blocked, blocked_reason: :grace))
        end

        it_behaves_like 'keeping a session that did not start', 'Secrets Manager does not allow writes'
      end
    end

    context 'when the run has more items' do
      before do
        create_item(variable)
      end

      it 'does not start a session' do
        expect(SecretsManagement::CiVariablesMigration::UpdateJobsWithDuoService).not_to receive(:new)

        response
      end
    end
  end

  it 'checks the entitlement through the job pickup cache' do
    expect(SecretsManagement::Entitlement).to receive(:for!)
      .with(group, user: user, cache_ttl: SecretsManagement::Entitlement::JOB_PICKUP_CACHE_TTL)
      .and_return(paid_entitlement)

    expect(response.payload).to eq(item_id: item.id, more_items: false)
  end

  it 'raises before claiming an item when the entitlement lookup fails, so the job retries', :aggregate_failures do
    allow(SecretsManagement::Entitlement).to receive(:for!).and_raise(StandardError, 'CustomersDot timed out')

    expect { response }.to raise_error(StandardError, 'CustomersDot timed out')
    expect(item.reload).to be_waiting
    expect(run.reload).to be_running
  end

  it 'leaves the items alone when the run finishes before the claim', :aggregate_failures do
    allow(SecretsManagement::Entitlement).to receive(:for!) do
      SecretsManagement::CiVariablesMigration::Run.find(run.id).finished!
      paid_entitlement
    end

    expect(response.payload).to eq(item_id: nil, more_items: false)
    expect(item.reload).to be_waiting
    expect(run.reload).to be_finished
  end

  it 'keeps the run finished when it finishes while the secret is created', :aggregate_failures do
    create_item(create(:ci_variable, project: project))
    allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
      allow(service).to receive(:execute).and_wrap_original do |method, **args|
        SecretsManagement::CiVariablesMigration::Run.find(run.id).finished!
        method.call(**args)
      end
    end

    expect(response.payload).to eq(item_id: item.id, more_items: false)
    expect(run.reload).to be_finished
  end

  context 'with another waiting item' do
    let!(:other_item) { create_item(create(:ci_variable, project: project)) }

    it 'processes the lowest one and asks for another job', :aggregate_failures do
      travel 1.minute

      expect(response.payload).to eq(item_id: item.id, more_items: true)
      expect(item.reload).to be_created
      expect(other_item.reload).to be_waiting
      expect(run.reload).to be_running
      expect(run.updated_at).to eq(Time.current)
    end
  end

  context 'when an item is left creating' do
    let!(:item) { create_item(variable, state: :creating) }
    let!(:waiting_item) { create_item(create(:ci_variable, project: project)) }

    it 'fails it as interrupted and processes the next one', :aggregate_failures do
      expect(response.payload).to eq(item_id: waiting_item.id, more_items: false)
      expect(item.reload).to have_attributes(state: 'failed', failure_reason: 'interrupted')
      expect(waiting_item.reload).to be_created
    end

    context 'when the run can no longer go on' do
      before do
        user.block!
      end

      it 'still fails it as interrupted' do
        response

        expect(item.reload).to have_attributes(state: 'failed', failure_reason: 'interrupted')
      end
    end
  end

  context 'when the run is not running' do
    before do
      run.finished!
    end

    it 'leaves the items alone', :aggregate_failures do
      expect(response.payload).to eq(item_id: nil, more_items: false)
      expect(item.reload).to be_waiting
    end
  end

  describe 'whole-run checks' do
    { block!: 'blocked', ban!: 'banned', deactivate!: 'deactivated' }.each do |transition, user_state|
      context "when the user is #{user_state}" do
        before do
          user.public_send(transition)
        end

        it_behaves_like 'ending the run', :access_lost
      end
    end

    context 'when the user was deleted' do
      before do
        run.update!(user: nil)
      end

      it_behaves_like 'ending the run', :access_lost
    end

    context 'when the user can no longer manage CI/CD variables' do
      let(:user) { create(:user, developer_of: project) }

      it_behaves_like 'ending the run', :access_lost
    end

    context 'when Secrets Manager is no longer licensed' do
      before do
        stub_licensed_features(native_secrets_management: false)
      end

      it_behaves_like 'ending the run', :access_lost
    end

    context 'when the entitlement blocks writes' do
      before do
        stub_secrets_manager_entitlement(state: :blocked)
        allow(SecretsManagement::Entitlement).to receive(:for!)
          .and_return(SecretsManagement::Entitlement.new(state: :blocked, blocked_reason: :grace))
      end

      it_behaves_like 'ending the run', :entitlement_blocked
    end

    context 'when the project is archived' do
      before do
        project.update!(archived: true)
      end

      it_behaves_like 'ending the run', :project_inactive
    end

    context 'when the project is archived and the entitlement lookup fails' do
      before do
        project.update!(archived: true)
        allow(SecretsManagement::Entitlement).to receive(:for!).and_raise(StandardError, 'CustomersDot timed out')
      end

      it_behaves_like 'ending the run', :project_inactive
    end

    context 'when the project is pending deletion' do
      before do
        project.update!(marked_for_deletion_at: Time.current)
      end

      it_behaves_like 'ending the run', :project_inactive
    end

    context 'when the secrets manager was disabled' do
      before do
        secrets_manager.initiate_deprovision!
      end

      it_behaves_like 'ending the run', :secrets_manager_inactive
    end

    context 'when the secrets manager was removed' do
      before do
        secrets_manager.delete
      end

      it_behaves_like 'ending the run', :secrets_manager_inactive
    end

    context 'when the secrets manager stores an old root namespace' do
      include_context 'with an active secrets manager on an old root namespace'

      it_behaves_like 'ending the run', :secrets_manager_inactive
    end
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(secrets_manager_ci_variables_migration_phase1: false)
    end

    it 'stops without claiming an item', :aggregate_failures do
      expect(response.payload).to eq(item_id: nil, more_items: false)
      expect(item.reload).to be_waiting
      expect(run.reload).to be_running
    end
  end

  describe 'variable checks' do
    context 'when the variable is gone' do
      before do
        variable.destroy!
      end

      it_behaves_like 'failing the item', :variable_changed
    end

    context 'when the key changed' do
      before do
        variable.update!(key: 'RENAMED_TOKEN')
      end

      it_behaves_like 'failing the item', :variable_changed
    end

    context 'when the environment scope changed' do
      before do
        variable.update!(environment_scope: 'staging')
      end

      it_behaves_like 'failing the item', :variable_changed
    end

    context 'when the variable became protected' do
      before do
        variable.update!(protected: true)
      end

      it 'keeps the branch chosen at start', :aggregate_failures do
        expect(response.payload).to eq(item_id: item.id, more_items: false)
        expect(item.reload).to be_created
      end
    end

    context 'when the item branch is no longer protected' do
      let!(:variable) { create(:ci_variable, :protected, project: project) }
      let!(:item) { create_item(variable, secret_branch: 'stable') }

      before do
        create(:protected_branch, project: project, name: 'main')
      end

      it_behaves_like 'failing the item', :variable_changed
    end

    context 'when a raw value can no longer be decrypted' do
      let!(:variable) { create(:ci_variable, project: project, raw: true) }

      before do
        variable.update_columns(encrypted_value: 'not-decryptable')
      end

      it_behaves_like 'failing the item', :variable_changed

      it 'does not track the decryption error, which could quote the value' do
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        response
      end
    end

    context 'when the value now refers to another variable' do
      before do
        variable.update!(value: 'uses $OTHER')
      end

      it_behaves_like 'failing the item', :variable_changed

      it 'fails the item for an escaped $$, which a job turns into $' do
        variable.update!(value: 'price$$')

        expect(response.payload).to eq(item_id: item.id, more_items: false)
        expect(item.reload).to have_attributes(state: 'failed', failure_reason: 'variable_changed')
      end

      it 'creates the secret when the variable is raw, so the reference is never expanded' do
        variable.update!(raw: true)

        expect(response.payload).to eq(item_id: item.id, more_items: false)
        expect(item.reload).to be_created
      end
    end
  end

  describe 'create failures' do
    context 'when a secret with the name exists' do
      before do
        SecretsManagement::ProjectSecrets::CreateService.new(project, user)
          .execute(name: 'API_TOKEN', value: 'other', environment: '*', branch: '*')
      end

      it_behaves_like 'failing the item', :secret_exists
    end

    context 'when the create service answers' do
      using RSpec::Parameterized::TableSyntax

      where(:create_response, :reason) do
        ServiceResponse.error(message: 'Busy', reason: :secret_operation_in_progress) | :secret_operation_in_progress
        ServiceResponse.error(message: 'Inactive', reason: :secrets_manager_inactive) | :secrets_manager_inactive
        ServiceResponse.error(message: 'Limit', reason: :secrets_limit_exceeded)      | :create_failed
        ServiceResponse.error(message: 'Invalid description')                         | :create_failed
      end

      with_them do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
            allow(service).to receive(:execute).and_return(create_response)
          end
        end

        it_behaves_like 'failing the item', params[:reason]
      end
    end

    context 'when OpenBao raises' do
      using RSpec::Parameterized::TableSyntax

      where(:error_class, :reason) do
        SecretsManagement::SecretsManagerClient::ServiceUnavailableError | :openbao_unavailable
        SecretsManagement::SecretsManagerClient::ConnectionError         | :openbao_unavailable
        SecretsManagement::SecretsManagerClient::ApiError                | :create_failed
        SecretsManagement::SecretsManagerClient::AuthenticationError     | :create_failed
      end

      with_them do
        before do
          allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
            allow(service).to receive(:execute)
              .and_raise(error_class, 'failed at "secrets/API_TOKEN"')
          end
        end

        it_behaves_like 'failing the item', params[:reason]

        it 'tracks only unexpected errors, without the path' do
          tracked = []
          allow(Gitlab::ErrorTracking).to receive(:track_exception) { |error, **| tracked << error.message }

          response

          expect(tracked).to eq(reason == :create_failed ? ['failed at "[REDACTED]"'] : [])
        end
      end
    end

    context 'when OpenBao denies the user permission' do
      before do
        allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
          allow(service).to receive(:execute)
            .and_raise(SecretsManagement::SecretsManagerClient::ApiError, '1 error occurred: permission denied')
        end
      end

      it_behaves_like 'failing the item', :access_lost

      it 'does not track the expected denial' do
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        response
      end
    end

    context 'when the OpenBao login fails with a denial message' do
      before do
        allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
          allow(service).to receive(:execute)
            .and_raise(SecretsManagement::SecretsManagerClient::AuthenticationError, 'permission denied')
        end
      end

      it_behaves_like 'failing the item', :create_failed

      it 'tracks it, because a failed login is not a revoked grant' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)

        response
      end
    end

    context 'when the create raises an unexpected error' do
      before do
        allow_next_instance_of(SecretsManagement::ProjectSecrets::CreateService) do |service|
          allow(service).to receive(:execute).and_raise(JSON::GeneratorError, 'source sequence is illegal/malformed')
        end
      end

      it_behaves_like 'failing the item', :create_failed

      it 'tracks only the error class' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(having_attributes(class: StandardError, message: 'JSON::GeneratorError'), project_id: project.id,
            item_id: item.id)

        response
      end
    end
  end
end
