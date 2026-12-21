# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::RunWorker, :gitlab_secrets_manager,
  feature_category: :secrets_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let!(:secrets_manager) { create(:project_secrets_manager, project: project) }
  let!(:run) { create(:secrets_manager_variable_migration_run, namespace: project.project_namespace, user: user) }
  let!(:items) do
    create_list(:ci_variable, 2, project: project).map do |variable|
      create(:secrets_manager_variable_migration_item, run: run, variable_id: variable.id,
        variable_key: variable.key, variable_environment_scope: variable.environment_scope)
    end
  end

  before do
    provision_project_secrets_manager(secrets_manager, user)
    stub_secrets_manager_entitlement
    allow(SecretsManagement::Entitlement).to receive(:for!).and_return(SecretsManagement::Entitlement.new(state: :paid))
  end

  after do
    cancel_exclusive_project_secret_operation_lease(project)
  end

  describe '#perform' do
    it 'creates one secret and queues the next job', :aggregate_failures do
      expect(described_class).to receive(:perform_async).with(run.id, {})

      described_class.new.perform(run.id)

      expect(items.map { |item| item.reload.state }).to eq(%w[created waiting])
    end

    it 'passes its params on to the next job' do
      expect(described_class).to receive(:perform_async).with(run.id, { 'key' => 'value' })

      described_class.new.perform(run.id, { 'key' => 'value' })
    end

    it 'passes the GitLab Duo params to the service' do
      expect(SecretsManagement::CiVariablesMigration::ProcessNextItemService).to receive(:new)
        .with(run, update_job_references: true, session_item_ids: [items.first.id]).and_call_original

      described_class.new.perform(run.id, { 'update_job_references' => true, 'session_item_ids' => [items.first.id] })
    end

    it 'does nothing when the run is gone' do
      expect(described_class).not_to receive(:perform_async)

      expect { described_class.new.perform(non_existing_record_id) }.not_to raise_error
    end

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [run.id] }

      it 'creates a secret per job and finishes the run', :aggregate_failures do
        allow(described_class).to receive(:perform_async)

        perform_idempotent_work

        expect(items.map { |item| item.reload.state }).to eq(%w[created created])
        expect(run.reload).to be_finished
        expect(described_class).to have_received(:perform_async).once
      end
    end
  end
end
