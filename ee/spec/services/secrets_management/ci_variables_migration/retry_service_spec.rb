# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::RetryService, :gitlab_secrets_manager,
  feature_category: :secrets_management do
  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let!(:run) do
    create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: user, state: :finished)
  end

  let!(:failed) { create_item(state: :failed, failure_reason: :secret_exists) }
  let!(:created) { create_item(state: :created) }
  let(:item_ids) { [failed.id] }
  let(:retrying_user) { user }

  subject(:response) do
    described_class.new(project, retrying_user, item_ids: item_ids, update_job_references: true).execute
  end

  before do
    provision_project_secrets_manager(secrets_manager, user)
    stub_secrets_manager_entitlement
  end

  def create_item(**attributes)
    create(:secrets_manager_variable_migration_item, run: run, **attributes)
  end

  context 'when another maintainer retries' do
    let(:retrying_user) { create(:user, maintainer_of: project) }

    it 'moves the failed items back to waiting in the same run, owned by them, and queues its job',
      :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
        .with(run.id, { 'update_job_references' => true, 'session_item_ids' => [failed.id] })

      expect(response.payload[:run]).to eq(run)
      expect(run.reload).to have_attributes(state: 'running', user: retrying_user)
      expect(failed.reload).to have_attributes(state: 'waiting', failure_reason: nil)
      expect(created.reload).to be_created
    end
  end

  shared_examples 'retrying nothing' do |reason|
    it "returns #{reason}", :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).not_to receive(:perform_async)

      expect(response).to have_attributes(error?: true, reason: reason)
      expect(failed.reload).to be_failed
    end
  end

  context 'when an item did not fail' do
    let(:item_ids) { [failed.id, created.id] }

    it_behaves_like 'retrying nothing', :invalid_items
  end

  context 'when the project has no migration run' do
    it 'returns invalid_items' do
      run.destroy!

      expect(response).to have_attributes(error?: true, reason: :invalid_items)
    end
  end

  context 'when a start replaces the run after the lookup' do
    before do
      SecretsManagement::CiVariablesMigration::Run.id_in(run.id).delete_all
      allow(SecretsManagement::CiVariablesMigration::Run).to receive(:for_namespace).and_return(run)
    end

    it 'returns invalid_items', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).not_to receive(:perform_async)

      expect(response).to have_attributes(error?: true, reason: :invalid_items)
    end
  end

  context 'when the run is stale' do
    let!(:waiting) { create_item(state: :waiting) }
    let!(:creating) { create_item(state: :creating) }

    before do
      run.update!(state: :running, updated_at: 16.minutes.ago)
    end

    it 'fails its unfinished items as interrupted, so the job creates only the retried ones', :aggregate_failures do
      expect(SecretsManagement::CiVariablesMigration::RunWorker).to receive(:perform_async)
        .with(run.id, { 'update_job_references' => true, 'session_item_ids' => [failed.id] })

      expect(response).to be_success
      expect(run.reload).to be_running
      expect(failed.reload).to be_waiting
      expect([waiting.reload, creating.reload]).to all(have_attributes(state: 'failed', failure_reason: 'interrupted'))
    end

    context 'when an item did not fail' do
      let(:item_ids) { [failed.id, created.id] }

      it 'changes nothing', :aggregate_failures do
        expect(response.reason).to eq(:invalid_items)
        expect(run.reload).to be_running
        expect([failed.reload, waiting.reload, creating.reload].map(&:state)).to eq(%w[failed waiting creating])
      end
    end
  end

  context 'when the run is still running' do
    before do
      run.running!
    end

    it_behaves_like 'retrying nothing', :run_in_progress
  end

  context 'when the user cannot manage CI/CD variables' do
    let(:retrying_user) { create(:user, developer_of: project) }

    it_behaves_like 'retrying nothing', :access_lost
  end

  context 'when OpenBao does not let the user create secrets' do
    before do
      allow_next_instance_of(SecretsManagement::CiVariablesMigration::Analysis) do |analysis|
        allow(analysis).to receive(:allowed?).and_return(false)
      end
    end

    it_behaves_like 'retrying nothing', :access_lost
  end

  context 'when the project cannot add that many secrets' do
    before do
      allow_next_instance_of(SecretsManagement::CiVariablesMigration::Analysis) do |analysis|
        allow(analysis).to receive(:remaining_secrets).and_return(0)
      end
    end

    it_behaves_like 'retrying nothing', :secrets_limit_exceeded
  end
end
