# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::ReconcileWorker, :aggregate_failures, :use_clean_rails_memory_store_caching,
  feature_category: :dap_triggers do
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:factory_item, freeze: false) { create(:ai_catalog_software_factory, :restricted, project: project) }
  let_it_be(:version_1, freeze: false) do
    create(:ai_catalog_software_factory_version, :released, item: factory_item, version: '1.0.0')
  end

  let_it_be(:version_2) do
    create(:ai_catalog_software_factory_version, :released, item: factory_item, version: '2.0.0')
  end

  let_it_be_with_reload(:consumer) do
    create(:ai_catalog_item_consumer, project: project, item: factory_item, pinned_version_prefix: '1.0.0')
  end

  let(:saved_result) { Ai::DapFactory::ReconcileResult.for(consumer) }

  subject(:perform) { described_class.new.perform(consumer.id, user.id) }

  def stub_reconcile(result)
    allow(Ai::DapFactory::ReconcileService).to receive(:new)
      .and_return(instance_double(Ai::DapFactory::ReconcileService, execute: result))
  end

  # @note Reasons are strings, as ReconcileService#record_failure stores them.
  def partial(*reasons, retryable: false)
    failed = reasons.map { |reason| { 'factory_key' => 'build', 'message' => 'Failed', 'reason' => reason } }

    ServiceResponse.error(message: 'Some triggers could not be applied', reason: :partial,
      payload: { summary: { 'failed' => failed }, retryable: retryable })
  end

  it 'defers only on the Patroni apdex and WAL rate indicators' do
    expect(described_class.database_health_check_attrs).to include(
      gitlab_schema: :gitlab_main_org,
      tables: [],
      indicators: [
        Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
        Gitlab::Database::HealthStatus::Indicators::WalRate
      ]
    )
  end

  describe '#perform' do
    it 'reconciles with the configuration of the version pinned when the job runs' do
      consumer.update!(pinned_version_prefix: '2.0.0')

      expect(Ai::DapFactory::ReconcileService).to receive(:new).with(
        factory_consumer: consumer, current_user: user,
        configuration: Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.load(version_2)
      ).and_return(instance_double(Ai::DapFactory::ReconcileService, execute: ServiceResponse.success))
      expect(Gitlab::AppJsonLogger).not_to receive(:warn)

      perform

      expect(saved_result).to have_attributes(status: 'applied', version: '2.0.0', retrying?: false, failures: [])
    end

    it 'does nothing when the consumer no longer exists' do
      expect(Ai::DapFactory::ReconcileService).not_to receive(:new)

      described_class.new.perform(non_existing_record_id, user.id)
    end

    it 'logs and builds nothing when the user no longer exists' do
      expect(Ai::DapFactory::ReconcileService).not_to receive(:new)
      expect(Gitlab::AppJsonLogger).to receive(:warn).with(
        hash_including('message' => 'Software Factory triggers were not built', 'error_type' => 'no_user',
          'factory_consumer_id' => consumer.id)
      )

      described_class.new.perform(consumer.id, non_existing_record_id)

      expect(saved_result).to have_attributes(status: 'failed', version: '1.0.0', reason: 'no_user')
    end

    it 'logs and builds nothing when the pinned version cannot be read' do
      version_1.update_column(:schema_version, 99)

      expect(Ai::DapFactory::ReconcileService).not_to receive(:new)
      expect(Gitlab::AppJsonLogger).to receive(:warn).with(
        hash_including(
          'message' => 'Software Factory triggers were not built',
          'error_type' => 'no_configuration',
          'gl_project_id' => project.id,
          'factory_consumer_id' => consumer.id
        )
      )

      perform

      expect(saved_result).to have_attributes(status: 'failed', reason: 'no_configuration')
    end

    it 'saves the refusal with no version when the pinned version no longer exists' do
      allow_next_found_instance_of(Ai::Catalog::ItemConsumer) do |found|
        allow(found).to receive(:pinned_version).and_return(nil)
      end

      perform

      expect(saved_result).to have_attributes(status: 'failed', version: nil, reason: 'no_configuration')
    end

    it 'does not log when the factory was disabled before the job ran' do
      stub_reconcile(ServiceResponse.error(message: 'Not enabled', reason: :not_enabled))

      expect(Gitlab::AppJsonLogger).not_to receive(:warn)

      perform

      expect(saved_result).to be_nil
    end

    it 'says no retry is coming when a retry finds the factory disabled' do
      Ai::DapFactory::ReconcileResult.from_response(partial('service_unavailable'), version: '1.0.0',
        retrying: true).save(consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save
      stub_reconcile(ServiceResponse.error(message: 'Not enabled', reason: :not_enabled))

      perform

      expect(saved_result).to have_attributes(status: 'partial', retrying?: false)
    end

    it 'raises so that Sidekiq retries when another Sync or Publish holds the lease' do
      stub_reconcile(ServiceResponse.error(message: 'Another Sync', reason: :lease_taken))

      expect(Gitlab::AppJsonLogger).not_to receive(:warn)
      expect { perform }.to raise_error(described_class::LeaseTakenError, 'Another Sync')
      expect(saved_result).to be_nil
    end

    it 'logs and saves the failures, and does not retry, when every failure needs a change first' do
      stub_reconcile(partial('invalid_config', 'flow_not_enabled'))

      expect(Gitlab::AppJsonLogger).to receive(:warn).with(
        hash_including(
          'message' => 'Software Factory triggers were not built',
          'error_type' => 'partial',
          'gl_project_id' => project.id,
          'error_message' => 'Some triggers could not be applied',
          'factory_consumer_id' => consumer.id
        )
      )

      expect { perform }.not_to raise_error
      expect(saved_result).to have_attributes(status: 'partial', retrying?: false)
      expect(saved_result.failures.pluck('reason')).to eq(%w[invalid_config flow_not_enabled])
    end

    it 'saves the result and raises so that Sidekiq retries when a failure may pass on a later run' do
      stub_reconcile(partial('validation_error', 'service_unavailable', retryable: true))

      expect { perform }.to raise_error(described_class::TransientFailureError)
      expect(saved_result).to have_attributes(status: 'partial', retrying?: true)
    end

    it 'saves the refusal when no trigger was attempted' do
      stub_reconcile(ServiceResponse.error(message: 'The user cannot manage flow triggers.', reason: :forbidden,
        payload: { summary: { 'failed' => [] } }))

      perform

      expect(saved_result).to have_attributes(status: 'failed', reason: 'forbidden')
    end
  end

  describe '#record_retries_exhausted' do
    let(:transient_error) { described_class::TransientFailureError.new('Some triggers could not be applied') }

    subject(:record) { described_class.new.record_retries_exhausted(consumer.id, error) }

    context 'when the last attempt failed with a failure that may pass later' do
      let(:error) { transient_error }

      it 'keeps the failures of the last attempt and says no retry is coming' do
        Ai::DapFactory::ReconcileResult.from_response(partial('service_unavailable'), version: '1.0.0',
          retrying: true).save(consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save

        record

        expect(saved_result).to have_attributes(status: 'partial', retrying?: false)
        expect(saved_result.failures.pluck('reason')).to eq(%w[service_unavailable])
      end

      it 'saves a failure when the last result is gone' do
        record

        expect(saved_result).to have_attributes(status: 'failed', version: '1.0.0', retrying?: false,
          reason: 'retries_exhausted')
      end
    end

    context 'when another error used up the retries' do
      let(:error) { StandardError.new('Database is down') }

      it 'replaces an older result and logs the error' do
        Ai::DapFactory::ReconcileResult.new(status: 'applied', version: '1.0.0')
          .save(consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save

        expect(Gitlab::AppJsonLogger).to receive(:warn).with(hash_including('error_type' => 'retries_exhausted',
          'error_message' => 'StandardError: Database is down', 'factory_consumer_id' => consumer.id))

        record

        expect(saved_result).to have_attributes(status: 'failed', reason: 'retries_exhausted')
      end
    end

    it 'saves a failure with no version when the pinned version no longer exists' do
      allow_next_found_instance_of(Ai::Catalog::ItemConsumer) do |found|
        allow(found).to receive(:pinned_version).and_return(nil)
      end

      described_class.new.record_retries_exhausted(consumer.id, StandardError.new('Database is down'))

      expect(saved_result).to have_attributes(status: 'failed', version: nil)
    end

    it 'does nothing when the consumer no longer exists' do
      expect { described_class.new.record_retries_exhausted(non_existing_record_id, transient_error) }
        .not_to raise_error
    end

    it 'runs when Sidekiq gives up on the job' do
      expect_next_instance_of(described_class) do |worker|
        expect(worker).to receive(:record_retries_exhausted).with(consumer.id, transient_error)
      end

      described_class.sidekiq_retries_exhausted_block.call({ 'args' => [consumer.id, user.id] }, transient_error)
    end
  end

  it 'retries after a fixed delay for lease contention and with the default back-off otherwise' do
    retry_in = described_class.sidekiq_retry_in_block

    expect(retry_in.call(1, described_class::LeaseTakenError.new, {})).to eq(described_class::LEASE_RETRY_DELAY.to_i)
    expect(retry_in.call(1, StandardError.new, {})).to be_nil
  end

  it 'stops retrying a failure that may pass later after the cap' do
    retry_in = described_class.sidekiq_retry_in_block
    error = described_class::TransientFailureError.new

    expect(retry_in.call(described_class::TRANSIENT_MAX_RETRIES - 1, error, {})).to be_nil
    expect(retry_in.call(described_class::TRANSIENT_MAX_RETRIES, error, {})).to eq(:kill)
  end

  it 'drops a duplicate only until the job starts, so a change during a running job gets its own run' do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executing)
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [consumer.id, user.id] }

    before do
      stub_reconcile(ServiceResponse.success(payload: { summary: { 'failed' => [] } }))
    end
  end
end
