# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Database::DbKeyBaseReencryptionPlannerWorker, feature_category: :cell do
  using RSpec::Parameterized::TableSyntax

  include DbKeyBaseHelpers

  let(:worker) { described_class.new }
  let(:operation_class) { Gitlab::Database::BackgroundOperation::WorkerCellLocal }
  let(:registry_tables) { Gitlab::Encryption::DbKeyBaseRotation::Registry.tables }
  let(:file_table_names) { %w[terraform_state_versions ci_pipeline_artifacts] }
  let(:operation_table_names) do
    registry_tables.map(&:name).reject { |name| name == 'p_ci_builds' } + file_table_names
  end

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }

  def current_rotation_id
    Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id
  end

  def pass_arguments(number)
    number == 0 ? ['db_key_base', current_rotation_id] : ['db_key_base', current_rotation_id, 'verify', number]
  end

  def operations(table_name = nil)
    Gitlab::Database.database_base_models.values.map(&:connection).uniq.flat_map do |connection|
      Gitlab::Database::SharedModel.using_connection(connection) do
        scope = operation_class.order(:id)
        scope = scope.where(table_name: table_name) if table_name
        scope.to_a
      end
    end
  end

  def rotation_state
    Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(current_rotation_id, key_family: :db_key_base)
  end

  def finish_operations(table_name, record_found_rows: false, record_rejected_rows: false)
    _, connection = operation_class.table_connection_info(table_name)

    Gitlab::Database::SharedModel.using_connection(connection) do
      operation_class.where(table_name: table_name).unfinished.find_each do |operation|
        _, _, _, pass_number = operation.job_arguments
        rotation_state.found_rows!(table_name, pass_number) if record_found_rows && pass_number
        rotation_state.rejected_rows!(table_name, pass_number) if record_rejected_rows && pass_number

        operation.finish!
      end
    end
  end

  # @note Like the detachment of their partitions, about 2 weeks after they finish
  def delete_completed_operations(table_name)
    _, connection = operation_class.table_connection_info(table_name)

    Gitlab::Database::SharedModel.using_connection(connection) do
      operation_class.where(table_name: table_name).completed.delete_all
    end
  end

  def fail_operations(table_name)
    _, connection = operation_class.table_connection_info(table_name)

    Gitlab::Database::SharedModel.using_connection(connection) do
      operation_class.where(table_name: table_name).unfinished.find_each do |operation|
        operation.execute! && operation.failure!
      end
    end
  end

  def transition_operations(table_name, event)
    _, connection = operation_class.table_connection_info(table_name)

    Gitlab::Database::SharedModel.using_connection(connection) do
      operation_class.where(table_name: table_name).with_statuses(:queued, :active, :paused).find_each do |operation|
        operation.public_send(:"#{event}!")
      end
    end
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [%w[web_hooks]] }

    before do
      stub_db_key_base_keys(old_key, new_key)
    end

    it 'enqueues one operation' do
      perform_idempotent_work

      expect(operations('web_hooks').size).to eq(1)
    end
  end

  it 'deduplicates until executing, with scheduled jobs', :aggregate_failures do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executing)
    expect(described_class.get_deduplication_options).to include(including_scheduled: true)
  end

  describe '#perform' do
    context 'with two keys' do
      before do
        stub_db_key_base_keys(old_key, new_key)
        stub_const("#{described_class}::MAX_UNFINISHED_OPERATIONS", operation_table_names.size)
      end

      it 'enqueues one operation per table except p_ci_builds', :aggregate_failures do
        worker.perform

        expect(operations.map(&:table_name)).to match_array(operation_table_names)
        expect(operations)
          .to all(have_attributes(job_arguments: ['db_key_base', current_rotation_id], status_name: :queued))
      end

      it 'enqueues the tables in the order of RotationTables' do
        worker.perform
        names = operations.sort_by(&:created_at).map(&:table_name)

        expect(names).to eq(Gitlab::Encryption::DbKeyBaseRotation::RotationTables.in_order.map(&:name))
      end

      it 'enqueues each table with the class for its key column' do
        worker.perform

        expect(operations.to_h { |operation| [operation.table_name, operation.job_class_name] }).to include(
          'web_hooks' => 'ReencryptEncryptedColumns',
          'project_settings' => 'ReencryptEncryptedColumnsByProjectId',
          'atlassian_identities' => 'ReencryptEncryptedColumnsByUserId',
          'terraform_state_versions' => 'ReencryptEncryptedFiles',
          'ci_pipeline_artifacts' => 'ReencryptEncryptedFiles'
        )
      end

      it 'only enqueues the given tables' do
        worker.perform(%w[web_hooks ci_variables])

        expect(operations.map(&:table_name)).to contain_exactly('web_hooks', 'ci_variables')
      end

      it 'does not enqueue a table twice' do
        2.times { worker.perform(%w[web_hooks]) }

        expect(operations('web_hooks').size).to eq(1)
      end

      it 'enqueues a verification pass from the beginning of a table whose first pass finished', :aggregate_failures do
        hook = create(:project_hook)
        worker.perform(%w[web_hooks])
        finish_operations('web_hooks')

        worker.perform(%w[web_hooks])

        expect(operations('web_hooks').last).to have_attributes(
          job_arguments: pass_arguments(1), min_cursor: [hook.id], status_name: :queued
        )
      end

      it 'enqueues verification passes once every first pass finished', :aggregate_failures do
        worker.perform(%w[web_hooks ci_variables])
        finish_operations('web_hooks')

        expect { worker.perform(%w[web_hooks ci_variables]) }.not_to change { operations.size }

        finish_operations('ci_variables')
        worker.perform(%w[web_hooks ci_variables])

        verification_operations = operations.select { |operation| operation.job_arguments.size > 2 }
        expect(verification_operations).to all(have_attributes(job_arguments: pass_arguments(1)))
        expect(verification_operations.map(&:table_name)).to contain_exactly('web_hooks', 'ci_variables')
      end

      # The files operation records a pass that leaves conflicts as one that found rows, as the rows one does
      it 'verifies a file table again after a pass that found rows, until a pass finds none', :aggregate_failures do
        table_names = %w[terraform_state_versions]
        worker.perform(table_names)
        finish_operations('terraform_state_versions')
        worker.perform(table_names)

        expect(operations('terraform_state_versions').last).to have_attributes(
          job_class_name: 'ReencryptEncryptedFiles', job_arguments: pass_arguments(1)
        )

        finish_operations('terraform_state_versions', record_found_rows: true)
        worker.perform(table_names)

        expect(rotation_state.table_status('terraform_state_versions')).to eq(1)
        expect(operations('terraform_state_versions').last.job_arguments).to eq(pass_arguments(2))

        finish_operations('terraform_state_versions')
        worker.perform(table_names)

        expect(rotation_state.table_status('terraform_state_versions')).to eq(:done)
      end

      describe 'verification passes' do
        def perform_passes(*passes_found_rows)
          worker.perform(%w[web_hooks])

          passes_found_rows.each do |found_rows|
            finish_operations('web_hooks', record_found_rows: found_rows)
            worker.perform(%w[web_hooks])
          end
        end

        it 'does not enqueue a table whose verification pass found no rows' do
          perform_passes(false, false)

          expect(operations('web_hooks').map(&:job_arguments).last).to eq(pass_arguments(1))
        end

        it 'enqueues another pass when a verification pass found rows' do
          perform_passes(false, true)

          expect(operations('web_hooks').last.job_arguments).to eq(pass_arguments(2))
        end

        it 'enqueues another pass when an operation of a verification pass failed', :aggregate_failures do
          perform_passes(false)
          fail_operations('web_hooks')
          worker.perform(%w[web_hooks])
          finish_operations('web_hooks')

          worker.perform(%w[web_hooks])

          expect(operations('web_hooks').map(&:job_arguments)).to eq([
            pass_arguments(0),
            pass_arguments(1),
            pass_arguments(1),
            pass_arguments(2)
          ])
        end

        it 'stops after the last verification pass, and logs it once', :aggregate_failures do
          perform_passes(false, *Array.new(described_class::MAX_VERIFICATION_PASSES - 1, true))
          finish_operations('web_hooks', record_found_rows: true)

          expect(Gitlab::AppLogger).to receive(:warn).once.with(hash_including(
            Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_verification_exhausted', table_name: 'web_hooks',
            key_family: 'db_key_base', exhausted_by: :max_verification_passes
          ))

          expect { 2.times { worker.perform(%w[web_hooks]) } }.not_to change { operations('web_hooks').size }
        end

        context 'with rejected rows, which may still be on the old key but no pass rotates' do
          before do
            perform_passes(false)
          end

          it 'exhausts the table after a verification pass that only found those, and logs it once',
            :aggregate_failures do
            finish_operations('web_hooks', record_rejected_rows: true)

            expect(Gitlab::AppLogger).to receive(:warn).once.with(hash_including(
              Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_verification_exhausted',
              table_name: 'web_hooks', exhausted_by: :rejected_rows
            ))

            expect { 2.times { worker.perform(%w[web_hooks]) } }.not_to change { operations('web_hooks').size }
            expect(rotation_state.table_status('web_hooks')).to eq(:exhausted)
          end

          it 'enqueues another pass when the verification pass also found rows' do
            finish_operations('web_hooks', record_found_rows: true, record_rejected_rows: true)

            worker.perform(%w[web_hooks])

            expect(operations('web_hooks').last.job_arguments).to eq(pass_arguments(2))
          end
        end

        it 'does not run a stopped verification pass again' do
          perform_passes(false)
          transition_operations('web_hooks', :stop)

          expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
        end

        context 'when the operations did not record their pass' do
          # As for operations that finished before the callback was deployed, or a callback that raised
          before do
            allow(Gitlab::BackgroundOperation::ReencryptEncryptedColumns).to receive(:operation_completed)
          end

          it 'records the finished first pass and enqueues the first verification pass', :aggregate_failures do
            perform_passes(false)

            expect(rotation_state.table_status('web_hooks')).to eq(0)
            expect(operations('web_hooks').last.job_arguments).to eq(pass_arguments(1))
          end

          it 'records a verification pass that found rows and enqueues the next one', :aggregate_failures do
            perform_passes(false, true)

            expect(rotation_state.table_status('web_hooks')).to eq(1)
            expect(operations('web_hooks').last.job_arguments).to eq(pass_arguments(2))
          end

          it 'records the table done after a verification pass that found no rows', :aggregate_failures do
            perform_passes(false, false)

            expect(rotation_state.table_status('web_hooks')).to eq(:done)
            expect(operations('web_hooks').last.job_arguments).to eq(pass_arguments(1))
          end

          it 'exhausts the table after a verification pass that only found rejected rows',
            :aggregate_failures do
            perform_passes(false)
            finish_operations('web_hooks', record_rejected_rows: true)

            expect(Gitlab::AppLogger).to receive(:warn).once.with(hash_including(
              table_name: 'web_hooks', exhausted_by: :rejected_rows
            ))

            expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
            expect(rotation_state.table_status('web_hooks')).to eq(:exhausted)
          end
        end

        context 'when the operations are detached' do
          it 'keeps a done table done' do
            perform_passes(false, false)
            delete_completed_operations('web_hooks')

            expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
          end

          it 'does not start an exhausted table over' do
            perform_passes(false, *Array.new(described_class::MAX_VERIFICATION_PASSES, true))
            delete_completed_operations('web_hooks')

            expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
          end

          it 'continues from the last finished pass', :aggregate_failures do
            perform_passes(false, true, true)
            delete_completed_operations('web_hooks')

            expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }

            finish_operations('web_hooks')
            worker.perform(%w[web_hooks])

            expect(operations('web_hooks').sole.job_arguments).to eq(pass_arguments(3))
            expect(rotation_state.table_status('web_hooks')).to eq(:done)
          end

          context 'when they ended between two runs of the planner' do
            it 'does not enqueue a finished first pass again' do
              worker.perform(%w[web_hooks])
              finish_operations('web_hooks')
              delete_completed_operations('web_hooks')

              worker.perform(%w[web_hooks])

              expect(operations('web_hooks').sole.job_arguments).to eq(pass_arguments(1))
            end

            it 'keeps a table whose verification pass found no rows done', :aggregate_failures do
              perform_passes(false)
              finish_operations('web_hooks')
              delete_completed_operations('web_hooks')

              expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
              expect(rotation_state.table_status('web_hooks')).to eq(:done)
            end

            it 'enqueues another pass when a verification pass found rows' do
              perform_passes(false)
              finish_operations('web_hooks', record_found_rows: true)
              delete_completed_operations('web_hooks')

              worker.perform(%w[web_hooks])

              expect(operations('web_hooks').sole.job_arguments).to eq(pass_arguments(2))
            end

            it 'enqueues a failed first pass again' do
              worker.perform(%w[web_hooks])
              fail_operations('web_hooks')
              delete_completed_operations('web_hooks')

              worker.perform(%w[web_hooks])

              expect(operations('web_hooks').sole.job_arguments).to eq(pass_arguments(0))
            end

            it 'enqueues another pass when a verification pass failed' do
              perform_passes(false)
              fail_operations('web_hooks')
              delete_completed_operations('web_hooks')
              worker.perform(%w[web_hooks])
              finish_operations('web_hooks')
              delete_completed_operations('web_hooks')

              worker.perform(%w[web_hooks])

              expect(operations('web_hooks').sole.job_arguments).to eq(pass_arguments(2))
            end
          end
        end
      end

      describe 'rotation completion' do
        before do
          rotation_tables = Gitlab::Encryption::DbKeyBaseRotation::RotationTables
          allow(rotation_tables).to receive(:in_order).and_call_original
          allow(rotation_tables).to receive(:in_order).with(nil).and_return(rotation_tables.in_order(%w[web_hooks]))
        end

        def perform_passes(table_names = nil)
          worker.perform(table_names)
          finish_operations('web_hooks')
          worker.perform(table_names)
          finish_operations('web_hooks')
        end

        it 'completes the rotation once every table is done' do
          perform_passes

          expect { worker.perform }.to change { rotation_state.completed? }.to(true)
        end

        it 'logs the completion once' do
          perform_passes

          expect(Gitlab::AppLogger).to receive(:info)
            .with(hash_including(Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_completed',
              key_family: 'db_key_base', rotation_id: rotation_state.rotation_id))
            .once

          2.times { worker.perform }
        end

        it 'does not complete the rotation for the given tables' do
          perform_passes(%w[web_hooks])

          expect { worker.perform(%w[web_hooks]) }.not_to change { rotation_state.completed? }
        end

        it 'does not complete the rotation while a table is not done' do
          worker.perform
          finish_operations('web_hooks')

          expect { worker.perform }.not_to change { rotation_state.completed? }
        end

        it 'does not complete the rotation with an exhausted table' do
          worker.perform
          (described_class::MAX_VERIFICATION_PASSES + 1).times do |pass_number|
            finish_operations('web_hooks', record_found_rows: pass_number > 0)
            worker.perform
          end

          expect { worker.perform }.not_to change { rotation_state.completed? }
        end

        it 'does not complete the rotation with a stopped table' do
          worker.perform
          transition_operations('web_hooks', :stop)

          expect { worker.perform }.not_to change { rotation_state.completed? }
        end
      end

      it 'enqueues a table again after its operation failed' do
        worker.perform(%w[web_hooks])
        fail_operations('web_hooks')

        expect { worker.perform(%w[web_hooks]) }.to change { operations('web_hooks').size }.by(1)
      end

      where(:event, :status) do
        :execute | 'active'
        :hold    | 'paused'
        :stop    | 'stopped'
      end

      with_them do
        it 'does not enqueue a table whose operation is in that status' do
          worker.perform(%w[web_hooks])
          transition_operations('web_hooks', event)

          expect { worker.perform(%w[web_hooks]) }.not_to change { operations('web_hooks').size }
        end
      end

      context 'with more tables than unfinished operations allowed' do
        # Tables of the main database, whose operations share its slots
        let(:table_names) { %w[application_settings integrations web_hooks] }

        before do
          stub_const("#{described_class}::MAX_UNFINISHED_OPERATIONS", 2)
        end

        it 'keeps its reschedule through deduplication', :clean_gitlab_redis_queues_metadata do
          Sidekiq::Testing.fake! do
            described_class.perform_async(table_names)
            described_class.perform_one

            expect(described_class.jobs)
              .to contain_exactly(a_hash_including('args' => [table_names], 'at' => be_present))
          end
        end

        it 'enqueues the first tables and reschedules itself for the others', :aggregate_failures do
          expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, table_names)

          worker.perform(table_names)

          expect(operations.map(&:table_name)).to contain_exactly('application_settings', 'integrations')
        end

        it 'counts the unfinished operations of tables it was not given', :aggregate_failures do
          worker.perform(table_names.first(2))

          expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, %w[web_hooks])

          worker.perform(%w[web_hooks])

          expect(operations('web_hooks')).to be_empty
        end

        it 'counts the unfinished operations of tables with encrypted files', :aggregate_failures do
          worker.perform(%w[application_settings terraform_state_versions])

          expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, %w[web_hooks])

          worker.perform(%w[web_hooks])

          expect(operations('web_hooks')).to be_empty
        end

        it 'counts paused operations', :aggregate_failures do
          worker.perform(table_names.first(2))
          transition_operations('application_settings', :hold)
          transition_operations('integrations', :hold)

          expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, %w[web_hooks])

          worker.perform(%w[web_hooks])

          expect(operations('web_hooks')).to be_empty
        end

        it 'counts the unfinished verification passes', :aggregate_failures do
          worker.perform(table_names.first(2))
          table_names.first(2).each { |name| finish_operations(name) }
          worker.perform(table_names.first(2))

          expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, %w[web_hooks])

          worker.perform(%w[web_hooks])

          expect(operations('web_hooks')).to be_empty
        end

        it 'gives each database its own slots', :aggregate_failures do
          skip_if_shared_database(:ci)

          expect(described_class).to receive(:perform_in)
            .with(described_class::RESCHEDULE_DELAY, [*table_names, 'ci_variables'])

          worker.perform([*table_names, 'ci_variables'])

          expect(operations.map(&:table_name))
            .to contain_exactly('application_settings', 'integrations', 'ci_variables')
        end

        it 'enqueues the others once operations finish', :aggregate_failures do
          allow(described_class).to receive(:perform_in)
          worker.perform(table_names)
          finish_operations('application_settings')

          expect(described_class).not_to receive(:perform_in)

          worker.perform(table_names)

          expect(operations.map(&:table_name)).to contain_exactly('application_settings', 'integrations', 'web_hooks')
        end
      end

      context 'with a new rotation' do
        let(:newer_key) { SecureRandom.hex(64) }

        it 'enqueues a table whose operation finished for the previous rotation', :aggregate_failures do
          hook = create(:project_hook)
          worker.perform(%w[web_hooks])
          finish_operations('web_hooks')

          stub_db_key_base_keys(old_key, new_key, newer_key)
          worker.perform(%w[web_hooks])

          new_operation = operations('web_hooks').last
          expect(new_operation.job_arguments).to eq(pass_arguments(0))
          expect(new_operation.min_cursor).to eq([hook.id])
        end
      end
    end

    context 'with a single key' do
      before do
        stub_db_key_base_keys(old_key)
      end

      it 'does nothing' do
        expect(operation_class).not_to receive(:enqueue)
        expect(described_class).not_to receive(:perform_in)

        worker.perform
      end
    end

    context 'when another run holds the lease' do
      include ExclusiveLeaseHelpers

      before do
        stub_db_key_base_keys(old_key, new_key)
        stub_exclusive_lease_taken(described_class.name.underscore, timeout: described_class::LEASE_TIMEOUT)
      end

      it 'enqueues nothing and reschedules itself' do
        expect(operation_class).not_to receive(:enqueue)
        expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_DELAY, %w[web_hooks])

        worker.perform(%w[web_hooks])
      end
    end

    context 'when the database is read-only' do
      before do
        stub_db_key_base_keys(old_key, new_key)
        allow(Gitlab::Database).to receive(:read_only?).and_return(true)
      end

      it 'does nothing' do
        expect(operation_class).not_to receive(:enqueue)
        expect(described_class).not_to receive(:perform_in)

        worker.perform
      end
    end
  end
end
