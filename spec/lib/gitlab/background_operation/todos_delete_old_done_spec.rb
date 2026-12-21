# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundOperation::TodosDeleteOldDone, :background_operation, feature_category: :notifications do
  let(:todos) { table(:todos) }

  let!(:organization) { table(:organizations).create!(name: 'organization', path: 'organization') }
  let!(:user) do
    table(:users).create!(
      username: 'testuser',
      email: 'testuser@example.com',
      projects_limit: 10,
      organization_id: organization.id
    )
  end

  let(:old_update) { Todo::RETENTION_PERIOD.ago - 1.day }
  let(:recent_update) { Todo::RETENTION_PERIOD.ago + 1.day }

  def operation
    described_class.new(
      min_cursor: [todos.minimum(:id)],
      max_cursor: [todos.maximum(:id)],
      batch_table: :todos,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: ::ApplicationRecord.connection
    )
  end

  def create_todo(state:, updated_at:, snoozed_until: nil)
    todos.create!(
      user_id: user.id,
      author_id: user.id,
      organization_id: organization.id,
      target_type: 'Key',
      action: Todo::SSH_KEY_EXPIRED,
      state: state,
      snoozed_until: snoozed_until,
      created_at: 1.year.ago,
      updated_at: updated_at
    )
  end

  it 'deletes done to-dos older than the retention period' do
    deleted = Array.new(3) { create_todo(state: 'done', updated_at: old_update) }

    operation.perform

    expect(todos.where(id: deleted.map(&:id))).to be_empty
  end

  it 'keeps every to-do that is not a done to-do past the retention period', :aggregate_failures do
    recently_done = create_todo(state: 'done', updated_at: recent_update)
    old_pending = create_todo(state: 'pending', updated_at: old_update)
    old_snoozed = create_todo(state: 'pending', updated_at: old_update, snoozed_until: 1.day.from_now)
    done_without_timestamp = create_todo(state: 'done', updated_at: old_update)
    todos.where(id: done_without_timestamp.id).update_all(updated_at: nil)

    operation.perform

    [recently_done, old_pending, old_snoozed, done_without_timestamp].each do |todo|
      expect(todos.exists?(todo.id)).to be(true)
    end
    expect(todos.find(done_without_timestamp.id).updated_at).to be_nil
  end

  it 'records the rows deleted in each sub-batch' do
    2.times do
      create_todo(state: 'done', updated_at: old_update)
      create_todo(state: 'pending', updated_at: old_update)
    end

    operation_run = operation
    operation_run.perform

    expect(operation_run.batch_metrics.affected_rows[:delete_all]).to match_array([1, 1])
  end

  context 'when the ops feature flag is disabled' do
    before do
      stub_feature_flags(todos_retention_policy: false)
    end

    it 'deletes nothing' do
      create_todo(state: 'done', updated_at: old_update)

      expect { operation.perform }.not_to change { todos.count }
    end

    it 'gives the batching strategy nothing to schedule' do
      create_todo(state: 'done', updated_at: old_update)

      next_batch = Gitlab::Database::Batch::Strategies::PrimaryKey.new(connection: ApplicationRecord.connection)
        .next_batch(:todos, batch_min_value: [todos.minimum(:id)], batch_size: 10, job_class: described_class)

      expect(next_batch).to be_nil
    end
  end
end
