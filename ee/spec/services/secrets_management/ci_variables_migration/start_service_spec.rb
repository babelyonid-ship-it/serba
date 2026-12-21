# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::StartService, :gitlab_secrets_manager, :freeze_time,
  feature_category: :secrets_management do
  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, group: group) }

  let(:user) { create(:user, maintainer_of: project) }
  let!(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let!(:variable) do
    create(:ci_variable, project: project, key: 'API_TOKEN', environment_scope: 'production', masked: true)
  end

  let(:rows) { [{ variable_id: variable.id, secret_name: 'PRODUCTION_TOKEN' }] }

  subject(:response) { described_class.new(project, user).execute(rows) }

  before do
    provision_project_secrets_manager(secrets_manager, user)
    stub_secrets_manager_entitlement
  end

  after do
    cancel_exclusive_project_secret_operation_lease(project)
  end

  def create_secret(name, migrated_from_variable_id: nil)
    SecretsManagement::ProjectSecrets::CreateService.new(project, user).execute(
      name: name, value: 'value', branch: '*', environment: '*', migrated_from_variable_id: migrated_from_variable_id
    )
  end

  def create_run(**attributes)
    create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: user, **attributes)
  end

  shared_examples 'rejecting the request' do |reason|
    it "returns #{reason} and starts nothing", :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).not_to receive(:perform_async)

      expect { response }.not_to change { SecretsManagement::CiVariablesMigration::Item.count }
      expect(response).to have_attributes(error?: true, reason: reason)
    end
  end

  it 'replaces the previous run with one item per row and queues the first job', :aggregate_failures do
    previous_run = create_run(state: :finished)
    previous_item = create(:secrets_manager_variable_migration_item, run: previous_run)

    expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
      .with(kind_of(Integer), { 'update_job_references' => false })

    run = response.payload[:run]

    expect(run).to have_attributes(state: 'running', user: user, namespace: project.project_namespace)
    expect(SecretsManagement::CiVariablesMigration::Run.exists?(previous_run.id)).to be(false)
    expect(SecretsManagement::CiVariablesMigration::Item.exists?(previous_item.id)).to be(false)
    expect(run.items).to contain_exactly(have_attributes(
      state: 'waiting', variable_id: variable.id, variable_key: 'API_TOKEN', variable_environment_scope: 'production',
      secret_name: 'PRODUCTION_TOKEN', secret_branch: '*', created_at: be_present
    ))
    expect(run.items).to all(be_valid)
  end

  it 'passes the GitLab Duo choice to the worker' do
    expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
      .with(kind_of(Integer), { 'update_job_references' => true })

    described_class.new(project, user).execute(rows, update_job_references: true)
  end

  it 'records the variable type' do
    variable.update!(variable_type: :file)

    expect(response.payload[:run].items.first.variable_type).to eq('file')
  end

  it 'reads no variable values and loads no encrypted columns', :aggregate_failures do
    expect(Ci::Variable).not_to receive(:attr_encrypted_decrypt)

    queries = ActiveRecord::QueryRecorder.new { expect(response).to be_success }.log.grep(/FROM "ci_variables"/)

    expect(queries).to be_present
    expect(queries).to all(exclude('encrypted_value'))
  end

  it 'limits an unprotected variable to a protected branch' do
    create(:protected_branch, project: project, name: 'main')
    rows.first[:branch] = 'main'

    expect(response.payload[:run].items.first.secret_branch).to eq('main')
  end

  it 'starts when the project has no secrets limit' do
    create_secret('EXISTING')
    stub_application_setting(project_secrets_limit: 0)

    expect(response).to be_success
  end

  context 'with a protected variable' do
    let!(:variable) { create(:ci_variable, :protected, project: project, masked: true) }

    before do
      create(:protected_branch, project: project, name: 'main')
      create(:protected_branch, project: project, name: 'stable')
      allow(project).to receive(:default_branch).and_return('main')
    end

    it 'uses the chosen branch' do
      rows.first[:branch] = 'stable'

      expect(response.payload[:run].items.first.secret_branch).to eq('stable')
    end

    it 'defaults to the default branch' do
      expect(response.payload[:run].items.first.secret_branch).to eq('main')
    end

    it 'accepts all branches' do
      rows.first[:branch] = '*'

      expect(response.payload[:run].items.first.secret_branch).to eq('*')
    end

    context 'with a branch that is not one of its options' do
      before do
        rows.first[:branch] = 'feature'
      end

      it_behaves_like 'rejecting the request', :invalid_variables
    end
  end

  describe 'request errors' do
    context 'with no rows' do
      let(:rows) { [] }

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with a variable the list does not offer, because it is not masked and no rule matched it' do
      let(:rows) { [{ variable_id: create(:ci_variable, project: project).id }] }

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with a variable of another project' do
      let(:rows) { [{ variable_id: create(:ci_variable, masked: true).id }] }

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with the same variable twice' do
      let(:rows) { [{ variable_id: variable.id }, { variable_id: variable.id }] }

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with a variable that cannot migrate' do
      before do
        variable.update!(environment_scope: 'review/*')
      end

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with a variable that already migrated' do
      before do
        create_secret('MOVED', migrated_from_variable_id: variable.id)
      end

      it_behaves_like 'rejecting the request', :invalid_variables
    end

    context 'with a secret name that has characters other than letters, digits and _' do
      let(:rows) { [{ variable_id: variable.id, secret_name: 'PRODUCTION-TOKEN' }] }

      it_behaves_like 'rejecting the request', :invalid_secret_names
    end

    context 'with a secret name longer than 255 characters' do
      let(:rows) { [{ variable_id: variable.id, secret_name: 'A' * 256 }] }

      it_behaves_like 'rejecting the request', :invalid_secret_names
    end

    context 'with the same secret name twice' do
      let(:other_variable) { create(:ci_variable, project: project, key: 'OTHER_TOKEN', masked: true) }
      let(:rows) do
        [
          { variable_id: variable.id, secret_name: 'PRODUCTION_TOKEN' },
          { variable_id: other_variable.id, secret_name: 'PRODUCTION_TOKEN' }
        ]
      end

      it_behaves_like 'rejecting the request', :invalid_secret_names
    end

    context 'with a secret name that a secret has' do
      before do
        create_secret('PRODUCTION_TOKEN')
      end

      it_behaves_like 'rejecting the request', :invalid_secret_names
    end

    context 'when the selection is larger than the remaining capacity' do
      before do
        create_secret('EXISTING')
        stub_application_setting(project_secrets_limit: 1)
      end

      it_behaves_like 'rejecting the request', :secrets_limit_exceeded

      it 'counts the secrets from the candidates list' do
        expect(SecretsManagement::ProjectSecretsCountService).not_to receive(:new)

        expect(response.reason).to eq(:secrets_limit_exceeded)
      end
    end

    context 'when listing the secrets fails' do
      before do
        allow_next_instance_of(SecretsManagement::ProjectSecrets::ListService) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Listing failed'))
        end
      end

      it 'returns the error and starts nothing', :aggregate_failures do
        expect(SecretsManagement::CiVariablesMigration::RunWorker).not_to receive(:perform_async)

        expect(response).to have_attributes(error?: true, message: 'Listing failed')
      end
    end

    context 'when a run is running' do
      let!(:run) { create_run }

      it 'rejects the request before listing the secrets', :aggregate_failures do
        expect(SecretsManagement::ProjectSecrets::ListService).not_to receive(:new)

        expect(response).to have_attributes(error?: true, reason: :run_in_progress)
        expect(run.reload).to be_running
      end

      context 'when it is stale' do
        before do
          run.update!(updated_at: (SecretsManagement::CiVariablesMigration::Run::STALE_AFTER + 1.second).ago)
        end

        it 'replaces it', :aggregate_failures do
          expect(response).to be_success
          expect(SecretsManagement::CiVariablesMigration::Run.exists?(run.id)).to be(false)
        end
      end
    end
  end

  context 'when another start replaces the previous run after the lookup' do
    it 'returns run_in_progress', :aggregate_failures do
      previous_run = create_run(state: :finished)
      SecretsManagement::CiVariablesMigration::Run.id_in(previous_run.id).delete_all
      allow(SecretsManagement::CiVariablesMigration::Run).to receive(:for_namespace).and_return(previous_run)

      expect(response).to have_attributes(error?: true, reason: :run_in_progress)
    end
  end

  context 'when another start begins a run after the lookup' do
    it 'returns run_in_progress and keeps that run', :aggregate_failures do
      running_run = create_run
      allow(SecretsManagement::CiVariablesMigration::Run).to receive(:for_namespace).and_return(nil, running_run)

      expect(response).to have_attributes(error?: true, reason: :run_in_progress)
      expect(running_run.reload).to be_running
    end
  end

  describe 'access' do
    context 'when the user cannot manage CI/CD variables' do
      let(:user) { create(:user, developer_of: project) }

      it_behaves_like 'rejecting the request', :access_lost
    end

    context 'when OpenBao does not let the user create secrets' do
      before do
        allow_next_instance_of(SecretsManagement::UserPermissions::ProjectEffectiveCapabilitiesService) do |service|
          allow(service).to receive(:execute).and_return({ 'create' => false, 'read_metadata' => true })
        end
      end

      it_behaves_like 'rejecting the request', :access_lost
    end

    context 'when the project is archived' do
      before do
        project.update!(archived: true)
      end

      it_behaves_like 'rejecting the request', :project_inactive
    end

    context 'when the entitlement blocks writes' do
      before do
        stub_secrets_manager_entitlement(state: :blocked)
      end

      it_behaves_like 'rejecting the request', :entitlement_blocked
    end
  end
end
