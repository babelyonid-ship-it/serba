# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundOperation::ReencryptEncryptedColumns, feature_category: :cell do
  include DbKeyBaseHelpers

  let_it_be(:project) { create(:project) }

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }

  def build_operation(
    operation_class, table_name, cursor_range,
    connection: ApplicationRecord.connection, key_family: 'db_key_base',
    rotation_id: described_class.current_rotation_id, pass_number: nil)
    operation_class.new(
      min_cursor: [cursor_range.begin],
      max_cursor: [cursor_range.end],
      batch_table: table_name,
      batch_column: operation_class.cursor_columns.first,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: connection,
      job_arguments: pass_number ? [key_family, rotation_id, 'verify', pass_number] : [key_family, rotation_id]
    )
  end

  def create_hook(key)
    create_with_key(key) { create(:project_hook, project: project, url: 'https://example.com/hook') }
  end

  describe '.current_rotation_id' do
    it 'differs for every ordered set of keys' do
      ids = [[old_key, new_key], [new_key, old_key], [new_key]].map do |keys|
        stub_db_key_base_keys(*keys)
        described_class.current_rotation_id
      end

      expect(ids.uniq.size).to eq(3)
    end

    it 'is the same for the same keys' do
      stub_db_key_base_keys(old_key, new_key)
      id = described_class.current_rotation_id

      stub_db_key_base_keys(old_key.dup, new_key.dup)

      expect(described_class.current_rotation_id).to eq(id).and match(/\A\h{16}\z/)
    end

    it 'digests keys that are not valid UTF-8' do
      stub_db_key_base_keys(old_key, "#{new_key}\xFF".b)

      expect(described_class.current_rotation_id).to match(/\A\h{16}\z/)
    end
  end

  describe '.job_class_name' do
    it 'names a class whose cursor is the primary key, for every table to re-encrypt' do
      Gitlab::Encryption::DbKeyBaseRotation::Registry.tables.each do |table|
        operation_class = "Gitlab::BackgroundOperation::#{described_class.job_class_name(table)}".constantize

        expect(operation_class.cursor_columns).to eq([table.key_columns.first.to_sym]), table.name
      end
    end
  end

  describe '.operation_completed' do
    let(:rotation_id) { described_class.current_rotation_id }
    let(:rotation_state) { Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(rotation_id) }

    let(:job_class_name) { 'ReencryptEncryptedColumns' }
    let(:job_arguments) { ['db_key_base', rotation_id] }

    let(:operation) do
      create(:background_operation_worker_cell_local, :active, job_class_name: job_class_name,
        table_name: 'web_hooks', column_name: 'id', job_arguments: job_arguments)
    end

    it 'records the finished first pass' do
      operation.finish!

      expect(rotation_state.table_status('web_hooks')).to eq(0)
    end

    it 'records nothing for a failed first pass', :aggregate_failures do
      operation.failure!

      expect(rotation_state.table_status('web_hooks')).to be_nil
      expect(rotation_state.found_rows?('web_hooks', 0)).to be(false)
    end

    it 'records nothing when the transition is rolled back' do
      operation
      operation.class.transaction do
        operation.finish!
        raise ActiveRecord::Rollback
      end

      expect(rotation_state.table_status('web_hooks')).to be_nil
    end

    context 'with a verification pass' do
      let(:job_arguments) { ['db_key_base', rotation_id, 'verify', 2] }

      it 'records the table done when the pass found no rows' do
        operation.finish!

        expect(rotation_state.table_status('web_hooks')).to eq(:done)
      end

      it 'records the pass when it found rows' do
        rotation_state.found_rows!('web_hooks', 2)
        operation.finish!

        expect(rotation_state.table_status('web_hooks')).to eq(2)
      end

      it 'records that a failed pass found rows', :aggregate_failures do
        operation.failure!

        expect(rotation_state.found_rows?('web_hooks', 2)).to be(true)
        expect(rotation_state.table_status('web_hooks')).to be_nil
      end
    end

    context 'with a subclass for another key column' do
      let(:job_class_name) { 'ReencryptEncryptedColumnsByProjectId' }

      it 'records the pass' do
        operation.finish!

        expect(rotation_state.table_status('web_hooks')).to eq(0)
      end
    end

    context 'with an operation of another rotation' do
      let(:job_arguments) { ['db_key_base', 'previous rotation'] }

      it 'records it for that rotation', :aggregate_failures do
        operation.finish!

        previous_state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new('previous rotation')

        expect(previous_state.table_status('web_hooks')).to eq(0)
        expect(rotation_state.table_status('web_hooks')).to be_nil
      end
    end
  end

  describe '#perform' do
    context 'with rows on the old key and on the current key' do
      let!(:old_hooks) { Array.new(2) { create_hook(old_key) } }
      let!(:new_hook) { create_hook(new_key) }
      let!(:outside_hook) { create_hook(old_key) }

      let(:operation) { build_operation(described_class, 'web_hooks', old_hooks.first.id..new_hook.id) }

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 're-encrypts the rows on the old key within the cursors', :aggregate_failures do
        operation.perform

        expect(WebHook.where(id: old_hooks).map { |hook| hook.attr_encrypted_encrypted_with(:url) })
          .to all(eq(:current))
        expect(WebHook.find(outside_hook.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
      end

      it 'records the count of each outcome in the job metrics' do
        operation.perform

        expect(operation.batch_metrics.affected_rows)
          .to eq(update_all: [2, 0], skipped: [0, 1], conflict: [0, 0], error: [0, 0])
      end

      it 'does not log when no row is left behind' do
        expect(Gitlab::AppLogger).not_to receive(:info)

        operation.perform
      end
    end

    context 'with a row that no key decrypts' do
      let!(:hook) { create_hook(SecureRandom.hex(64)) }

      before do
        stub_db_key_base_keys(old_key, new_key)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'logs the counts of the job' do
        expect(Gitlab::AppLogger).to receive(:info).with(
          Labkit::Fields::CLASS_NAME => described_class.name,
          Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_rows_left',
          table_name: 'web_hooks',
          key_family: 'db_key_base',
          rotation_id: described_class.current_rotation_id,
          reencrypted_count: 0, skipped_count: 0, conflict_count: 0, error_count: 1, rejected_count: 0
        )

        build_operation(described_class, 'web_hooks', hook.id..hook.id).perform
      end
    end

    describe 'found rows' do
      let!(:old_hook) { create_hook(old_key) }
      let!(:new_hook) { create_hook(new_key) }

      let(:rotation_state) { Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(described_class.current_rotation_id) }

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      def perform(cursor_range, pass_number:)
        build_operation(described_class, 'web_hooks', cursor_range, pass_number: pass_number).perform
      end

      def stub_counts(conflict: 0, error: 0, rejected: 0)
        allow_next_instance_of(Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor) do |reencryptor|
          allow(reencryptor).to receive(:reencrypt).and_return(
            Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor::Counts.new(0, 0, conflict, error, rejected)
          )
        end
      end

      it 'records a verification pass that re-encrypts rows' do
        perform(old_hook.id..new_hook.id, pass_number: 2)

        expect([1, 2].map { |pass_number| rotation_state.found_rows?('web_hooks', pass_number) }).to eq([false, true])
      end

      it 'records a verification pass that has a conflict' do
        stub_counts(conflict: 1)

        perform(new_hook.id..new_hook.id, pass_number: 1)

        expect(rotation_state.found_rows?('web_hooks', 1)).to be(true)
      end

      it 'does not record a verification pass that only finds rows that no key decrypts' do
        stub_counts(error: 1)

        perform(new_hook.id..new_hook.id, pass_number: 1)

        expect(rotation_state.found_rows?('web_hooks', 1)).to be(false)
      end

      it 'records apart a verification pass that finds rows whose values the database rejected', :aggregate_failures do
        stub_counts(error: 1, rejected: 1)

        perform(new_hook.id..new_hook.id, pass_number: 1)

        expect(rotation_state.found_rows?('web_hooks', 1)).to be(false)
        expect(rotation_state.rejected_rows?('web_hooks', 1)).to be(true)
      end

      it 'records apart a verification pass that finds rows that more than one key decrypts', :aggregate_failures do
        allow(WebHook).to receive(:attr_encrypted_decrypt_with_keys)
          .and_raise(Gitlab::EncryptedAttribute::AmbiguousDecryptionError)

        perform(old_hook.id..old_hook.id, pass_number: 1)

        expect(rotation_state.found_rows?('web_hooks', 1)).to be(false)
        expect(rotation_state.rejected_rows?('web_hooks', 1)).to be(true)
      end

      it 'does not record a verification pass that only skips rows' do
        perform(new_hook.id..new_hook.id, pass_number: 1)

        expect(rotation_state.found_rows?('web_hooks', 1)).to be(false)
      end

      it 'does not record the first pass' do
        expect(Gitlab::Encryption::DbKeyBaseRotation::RotationState).not_to receive(:new)

        perform(old_hook.id..new_hook.id, pass_number: nil)
      end
    end

    context 'with a row edited during the job' do
      it 'logs the conflict' do
        hook = create_hook(old_key)
        stub_db_key_base_keys(old_key, new_key)
        allow_next_instance_of(Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor) do |reencryptor|
          allow(reencryptor).to receive(:reencrypt)
            .and_return(Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor::Counts.new(0, 0, 1, 0, 0))
        end

        expect(Gitlab::AppLogger).to receive(:info)
          .with(a_hash_including(conflict_count: 1, error_count: 0))

        build_operation(described_class, 'web_hooks', hook.id..hook.id).perform
      end
    end

    context 'when the cursors hold no rows' do
      it 'counts nothing' do
        operation = build_operation(described_class, 'web_hooks', non_existing_record_id..non_existing_record_id)

        operation.perform

        expect(operation.batch_metrics.affected_rows).to eq(update_all: [0], skipped: [0], conflict: [0], error: [0])
      end
    end

    context 'when the keys are not the ones of the rotation' do
      it 'raises before re-encrypting anything', :aggregate_failures do
        hook = create_hook(old_key)
        stub_db_key_base_keys(old_key, new_key)
        operation = build_operation(described_class, 'web_hooks', hook.id..hook.id, rotation_id: 'abcd')

        expect { operation.perform }.to raise_error(described_class::RotationMismatchError,
          "the current db_key_base rotation is #{described_class.current_rotation_id}, not abcd")
        expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
      end
    end

    context 'when the key family is unknown' do
      it 'raises before re-encrypting anything', :aggregate_failures do
        hook = create_hook(old_key)
        stub_db_key_base_keys(old_key, new_key)
        operation = build_operation(described_class, 'web_hooks', hook.id..hook.id, key_family: 'other_family')

        expect { operation.perform }.to raise_error(ArgumentError, 'Unknown key family: "other_family"')
        expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
      end
    end

    context 'with the job arguments of an operation without a key family' do
      it 'raises before re-encrypting anything', :aggregate_failures do
        hook = create_hook(old_key)
        stub_db_key_base_keys(old_key, new_key)
        rotation_id = described_class.current_rotation_id
        operation = described_class.new(
          min_cursor: [hook.id], max_cursor: [hook.id], batch_table: 'web_hooks', batch_column: :id,
          sub_batch_size: 2, pause_ms: 0, connection: ApplicationRecord.connection, job_arguments: [rotation_id]
        )

        expect { operation.perform }.to raise_error(ArgumentError, "Unknown key family: #{rotation_id.inspect}")
        expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
      end
    end

    context 'when the connection is not the table\'s database' do
      it 'raises' do
        skip_if_shared_database(:ci)

        expect { build_operation(described_class, 'p_ci_builds', 1..1).perform }
          .to raise_error(ArgumentError, 'p_ci_builds is in gitlab_ci, which the main database does not serve')
      end
    end

    context 'when the cursor is not the first column of the table\'s primary key' do
      it 'raises' do
        expect { build_operation(described_class, 'project_error_tracking_settings', 1..1).perform }
          .to raise_error(ArgumentError, 'project_error_tracking_settings is keyed on project_id, not on id; ' \
            'enqueue ReencryptEncryptedColumnsByProjectId')
      end
    end

    context 'with a table keyed on project_id' do
      it 're-encrypts its rows' do
        setting = create_with_key(old_key) { create(:project_error_tracking_setting, project: project) }
        stub_db_key_base_keys(old_key, new_key)

        build_operation(Gitlab::BackgroundOperation::ReencryptEncryptedColumnsByProjectId,
          'project_error_tracking_settings', project.id..project.id).perform

        expect(ErrorTracking::ProjectErrorTrackingSetting.find(setting.project_id).attr_encrypted_encrypted_with(:token))
          .to eq(:current)
      end
    end

    context 'with the partitioned pipeline variables table' do
      let_it_be(:pipeline) { create(:ci_pipeline, project: project) }

      let!(:variables) do
        create_with_key(old_key) { Array.new(3) { create(:ci_pipeline_variable, pipeline: pipeline) } }
      end

      let(:operation) do
        build_operation(described_class, 'p_ci_pipeline_variables', variables.first.id..variables.last.id,
          connection: Ci::ApplicationRecord.connection)
      end

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 're-encrypts the rows on the CI connection', :aggregate_failures do
        operation.perform

        reencrypted = Ci::PipelineVariable.where(id: variables)

        expect(reencrypted.map { |variable| variable.attr_encrypted_encrypted_with(:value) }).to all(eq(:current))
        expect(operation.batch_metrics.affected_rows)
          .to eq(update_all: [2, 1], skipped: [0, 0], conflict: [0, 0], error: [0, 0])
      end

      it 'reads the rows of the partitions of the sub-batch only', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { operation.perform }
        reads = recorder.log.grep(/\ASELECT .*"encrypted_value"/)

        expect(reads.size).to eq(2)
        expect(reads).to all(include(%("p_ci_pipeline_variables"."partition_id" = #{variables.first.partition_id})))
      end

      it 'counts nothing when the rows of a sub-batch are deleted before it is read' do
        allow(operation).to receive(:each_sub_batch).and_wrap_original do |method, &block|
          method.call do |sub_batch|
            Ci::PipelineVariable.where(id: variables.map(&:id)).delete_all
            block.call(sub_batch)
          end
        end

        operation.perform

        expect(operation.batch_metrics.affected_rows)
          .to eq(update_all: [0, 0], skipped: [0, 0], conflict: [0, 0], error: [0, 0])
      end
    end

    context 'with a table that has no column encrypted with db_key_base' do
      it 'raises' do
        expect { build_operation(described_class, 'emails', 1..1).perform }
          .to raise_error(ArgumentError, 'emails has no column encrypted with db_key_base')
      end
    end
  end
end
