# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Checks::BatchedBackgroundMigrations, feature_category: :database do
  describe '#execute' do
    let(:connection) { ApplicationRecord.connection }

    subject(:result) { described_class.new(connection).execute }

    def codes
      result[:findings].pluck(:code)
    end

    context 'with no batched background migrations' do
      it 'reports nothing', :aggregate_failures do
        expect(result[:findings]).to be_empty
        expect(result[:severity]).to be_nil
        expect(result[:counts]).to eq({})
        expect(result[:migrations]).to eq([])
        expect(result[:migrations_capped]).to be(false)
      end
    end

    context 'with only finished and finalized migrations' do
      before do
        create(:batched_background_migration, :finished)
        create(:batched_background_migration, :finalized)
      end

      it 'reports nothing', :aggregate_failures do
        expect(result[:findings]).to be_empty
        expect(result[:migrations]).to eq([])
      end
    end

    context 'with a failed migration' do
      let!(:migration) do
        create(:batched_background_migration, :failed,
          job_class_name: 'BackfillThing', table_name: :issues, column_name: :iid)
      end

      it 'reports an error and lists the migration', :aggregate_failures do
        expect(result[:findings].pluck(:code, :severity))
          .to eq([%w[batched_background_migrations_failed error]])
        expect(result[:severity]).to eq('error')
        expect(result[:counts]).to eq({ 'error' => 1 })
        expect(result[:migrations]).to match([
          a_hash_including(id: migration.id, job_class_name: 'BackfillThing', table_name: 'issues', column_name: 'iid',
            status: 'failed')
        ])
        expect(result[:migrations_capped]).to be(false)
      end
    end

    context 'with paused, active and finalizing migrations' do
      before do
        create(:batched_background_migration, :paused)
        create(:batched_background_migration, :active)
        create(:batched_background_migration, :finalizing)
      end

      it 'reports one warning that counts them all', :aggregate_failures do
        expect(result[:findings].pluck(:code, :severity))
          .to eq([%w[batched_background_migrations_unfinished warning]])
        expect(result[:findings].first[:message]).to match(/\b3\b/)
        expect(result[:migrations].pluck(:status)).to eq(%w[paused active finalizing])
      end
    end

    context 'with failed and unfinished migrations' do
      before do
        create(:batched_background_migration, :failed)
        create(:batched_background_migration, :active)
      end

      it 'reports both findings with the worst severity', :aggregate_failures do
        expect(codes).to contain_exactly(
          'batched_background_migrations_failed', 'batched_background_migrations_unfinished'
        )
        expect(result[:severity]).to eq('error')
      end
    end

    context 'when an unfinished migration is older than a failed one' do
      before do
        create(:batched_background_migration, :active)
        create(:batched_background_migration, :failed)
      end

      it 'lists the failed migration first' do
        expect(result[:migrations].pluck(:status)).to eq(%w[failed active])
      end
    end

    context 'when more migrations match than the limit' do
      before do
        stub_const("#{described_class}::MIGRATIONS_LIMIT", 2)

        create(:batched_background_migration, :active)
        create(:batched_background_migration, :active)
        create(:batched_background_migration, :failed)
      end

      it 'lists only the limit but counts every migration', :aggregate_failures do
        expect(result[:migrations].pluck(:status)).to eq(%w[failed active])
        expect(result[:migrations_capped]).to be(true)
        expect(result[:counts]).to eq({ 'error' => 1, 'warning' => 1 })
        expect(result[:findings].pluck(:message)).to include(match(/\b2\b/))
      end
    end

    context 'when exactly the limit of migrations match' do
      before do
        stub_const("#{described_class}::MIGRATIONS_LIMIT", 2)

        create(:batched_background_migration, :active)
        create(:batched_background_migration, :failed)
      end

      it 'lists them all and does not report a cap', :aggregate_failures do
        expect(result[:migrations].pluck(:status)).to eq(%w[failed active])
        expect(result[:migrations_capped]).to be(false)
      end
    end

    context 'with a migration of a schema that belongs to another database' do
      let!(:migration) { create(:batched_background_migration, :failed) }

      before do
        create(:batched_background_migration, :failed, gitlab_schema: :gitlab_geo)
        create(:batched_background_migration, :active, gitlab_schema: :gitlab_geo)
      end

      it 'reports only the migration of this database', :aggregate_failures do
        expect(codes).to eq(['batched_background_migrations_failed'])
        expect(result[:counts]).to eq({ 'error' => 1 })
        expect(result[:migrations].pluck(:id)).to eq([migration.id])
      end
    end

    context 'when the table does not exist' do
      before do
        allow(connection).to receive(:table_exists?).and_call_original
        allow(connection).to receive(:table_exists?).with('batched_background_migrations').and_return(false)
      end

      context 'on a database that holds the table' do
        it 'reports only that it did not check', :aggregate_failures do
          expect(result[:findings].pluck(:code, :severity))
            .to eq([%w[batched_background_migrations_not_checked warning]])
          expect(result[:migrations]).to eq([])
          expect(result[:migrations_capped]).to be(false)
        end
      end

      context 'on a database that is not meant to hold the table' do
        before do
          allow(Gitlab::Database).to receive(:gitlab_schemas_for_connection)
            .with(connection).and_return(%i[gitlab_internal gitlab_geo])
        end

        it 'reports nothing', :aggregate_failures do
          expect(result[:findings]).to be_empty
          expect(result[:severity]).to be_nil
          expect(result[:counts]).to eq({})
          expect(result[:migrations]).to eq([])
          expect(result[:migrations_capped]).to be(false)
        end
      end
    end

    context 'when the connection schemas are unknown' do
      before do
        allow(Gitlab::Database).to receive(:gitlab_schemas_for_connection).and_call_original
        allow(Gitlab::Database).to receive(:gitlab_schemas_for_connection).with(connection).and_return(nil)
        allow(connection).to receive(:table_exists?).and_call_original
        allow(connection).to receive(:table_exists?).with('batched_background_migrations').and_return(false)
      end

      it 'still checks the database', :aggregate_failures do
        expect(result[:findings].pluck(:code)).to eq(['batched_background_migrations_not_checked'])
      end

      context 'when the table exists' do
        before do
          allow(connection).to receive(:table_exists?).and_call_original
          create(:batched_background_migration, :failed, gitlab_schema: :gitlab_geo)
        end

        it 'reports migrations of every schema' do
          expect(codes).to eq(['batched_background_migrations_failed'])
        end
      end
    end

    describe 'status constants' do
      let(:states) do
        Gitlab::Database::BackgroundMigration::BatchedMigration.state_machine.states
          .to_h { |state| [state.value, state.name.to_s] }
      end

      it 'name every state of the BatchedMigration state machine except the done ones' do
        expect(described_class::STATUS_NAMES).to eq(states.except(3, 6))
        expect(states.values_at(3, 6)).to eq(%w[finished finalized])
      end

      it 'report every state that is not done' do
        expect([described_class::FAILED, *described_class::UNFINISHED])
          .to match_array(described_class::STATUS_NAMES.keys)
      end
    end
  end
end
