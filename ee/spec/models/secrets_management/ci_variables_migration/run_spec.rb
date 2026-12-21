# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::Run, feature_category: :secrets_management do
  subject(:run) { create(:secrets_manager_variable_migration_run) }

  describe 'associations' do
    it { is_expected.to belong_to(:namespace).required }
    it { is_expected.to belong_to(:user).optional }
    it { is_expected.to have_many(:items).class_name('SecretsManagement::CiVariablesMigration::Item') }
  end

  describe 'enums' do
    it { is_expected.to define_enum_for(:state).with_values(running: 0, finished: 1) }
  end

  describe 'one run per namespace' do
    it 'is enforced by the database' do
      duplicate = build(:secrets_manager_variable_migration_run, namespace: run.namespace)

      expect { duplicate.save! }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe 'loose foreign key on user_id' do
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_nullify do
      let!(:parent) { create(:user) }
      let!(:model) { create(:secrets_manager_variable_migration_run, user: parent) }
    end
  end

  describe '#interrupt_creating_items!' do
    it 'fails the creating items as interrupted', :aggregate_failures do
      creating = create(:secrets_manager_variable_migration_item, run: run, state: :creating)
      waiting = create(:secrets_manager_variable_migration_item, run: run)

      run.interrupt_creating_items!

      expect(creating.reload).to have_attributes(state: 'failed', failure_reason: 'interrupted')
      expect(waiting.reload).to be_waiting
    end
  end

  describe '#claim_next_item!', :freeze_time do
    before do
      run.update!(updated_at: 1.hour.ago)
    end

    it 'moves the lowest waiting item to creating and touches the run', :aggregate_failures do
      first = create(:secrets_manager_variable_migration_item, run: run)
      create(:secrets_manager_variable_migration_item, run: run)

      expect(run.claim_next_item!).to eq(first)
      expect(first.reload).to be_creating
      expect(run.reload.updated_at).to eq(Time.current)
    end

    it 'touches the run and returns nil when no item is waiting', :aggregate_failures do
      expect(run.claim_next_item!).to be_nil
      expect(run.reload.updated_at).to eq(Time.current)
    end
  end

  describe '#retry_failed_items!' do
    using RSpec::Parameterized::TableSyntax

    let!(:failed) do
      create(:secrets_manager_variable_migration_item, run: run, state: :failed, failure_reason: :create_failed)
    end

    let!(:created) { create(:secrets_manager_variable_migration_item, run: run, state: :created) }
    let!(:other_run_failed) { create(:secrets_manager_variable_migration_item, state: :failed) }

    it 'moves the failed items back to waiting and clears their failure reason' do
      expect(run.retry_failed_items!([failed.id])).to be(true)
      expect(failed.reload).to have_attributes(state: 'waiting', failure_reason: nil)
    end

    where(:case_name, :other_item) do
      'an item that did not fail' | ref(:created)
      'a failed item of another run' | ref(:other_run_failed)
      'the same ID twice' | ref(:failed)
    end

    with_them do
      it 'changes nothing' do
        expect(run.retry_failed_items!([failed.id, other_item.id])).to be(false)
        expect([failed, other_run_failed].map { |item| item.reload.state }).to all(eq('failed'))
      end
    end
  end

  describe '#waiting_items?' do
    it 'is true while an item is waiting' do
      expect { create(:secrets_manager_variable_migration_item, run: run) }
        .to change { run.waiting_items? }.from(false).to(true)
    end
  end

  describe '#close!' do
    let!(:waiting) { create(:secrets_manager_variable_migration_item, run: run) }
    let!(:creating) { create(:secrets_manager_variable_migration_item, run: run, state: :creating) }
    let!(:created) { create(:secrets_manager_variable_migration_item, run: run, state: :created) }
    let!(:failed) do
      create(:secrets_manager_variable_migration_item, run: run, state: :failed, failure_reason: :create_failed)
    end

    it 'fails waiting and creating items with the reason, and finishes the run', :aggregate_failures do
      run.close!(failure_reason: :access_lost)

      expect(run.reload).to be_finished
      expect([waiting, creating].map { |item| item.reload.attributes.values_at('state', 'failure_reason') })
        .to all(eq(%w[failed access_lost]))
    end

    it 'leaves created and failed items untouched' do
      expect do
        travel_to(1.hour.from_now) do
          run.close!(failure_reason: :interrupted)
        end
      end.not_to change { [created, failed].map { |item| item.reload.attributes } }
    end
  end

  describe '#stale?', :freeze_time do
    it 'is true only for a running run untouched for longer than the stale limit', :aggregate_failures do
      run.update!(updated_at: 15.minutes.ago)
      expect(run).not_to be_stale

      run.update!(updated_at: 16.minutes.ago)
      expect(run).to be_stale

      run.update_columns(state: :finished)
      expect(run).not_to be_stale
    end
  end
end
