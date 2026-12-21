# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Todos::SnoozingService, feature_category: :team_planning, factory_default: :keep do
  let_it_be(:project) { create_default(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:issue) { create_default(:issue) }
  let(:service) { described_class.new }

  describe '#snooze_todo' do
    let_it_be(:time1) { Time.utc(2024, 9, 12, 19, 0, 0) }
    let_it_be(:time2) { Time.utc(2024, 9, 13, 3, 0, 0) }
    let_it_be_with_reload(:todo) { create(:todo, :pending, user: user) }

    context 'when the todo has not been snoozed yet' do
      it 'snoozes the todo until the provided time' do
        expect do
          service.snooze_todo(todo, time1)
          todo.reload
        end.to change { todo.snoozed_until }.to(time1)
      end
    end

    context 'when the todo is already snoozed' do
      let_it_be_with_reload(:todo) { create(:todo, :pending, snoozed_until: time1, user: user) }

      it 'changes the snoozed_until timestamp' do
        service.snooze_todo(todo, time2)
        todo.reload

        expect(todo.snoozed_until).to eq(time2)
      end
    end

    context 'when the update fails' do
      before do
        errors = ActiveModel::Errors.new(todo)
        errors.add(:base, 'An error occurred')
        allow(todo).to receive_messages(update: false, errors: errors)
      end

      it 'raises an error' do
        response = service.snooze_todo(todo, time1)

        expect(response).to be_error
        expect(response.message).to eq(["An error occurred"])
      end
    end
  end

  describe '#un_snooze_todo' do
    let_it_be(:snoozed_until) { Time.utc(2024, 9, 12, 19, 0, 0) }
    let_it_be_with_reload(:todo) { create(:todo, :pending, snoozed_until: snoozed_until, user: user) }

    context 'when the todo is snoozed' do
      it 'un-snoozes the todo' do
        expect do
          service.un_snooze_todo(todo)
          todo.reload
        end.to change { todo.snoozed_until }.to(nil)
      end
    end

    context 'when the update fails' do
      before do
        errors = ActiveModel::Errors.new(todo)
        errors.add(:base, 'An error occurred')
        allow(todo).to receive_messages(update: false, errors: errors)
      end

      it 'raises an error' do
        response = service.un_snooze_todo(todo)

        expect(response).to be_error
        expect(response.message).to eq(["An error occurred"])
      end
    end
  end

  describe '#snooze_todos' do
    let_it_be(:time) { 8.hours.from_now }
    let_it_be(:todo1) { create(:todo, :pending, user: user) }
    let_it_be(:todo2) { create(:todo, :pending, user: user, snoozed_until: 1.hour.ago) }
    let(:todos) { Todo.where(id: [todo1.id, todo2.id]) }

    it 'snoozes all todos and responds with the updated todo ids', :aggregate_failures do
      response = service.snooze_todos(todos, time)

      expect(todo1.reload.snoozed_until).to be_within(1.second).of(time)
      expect(todo2.reload.snoozed_until).to be_within(1.second).of(time)
      expect(response).to match_array [todo1.id, todo2.id]
    end
  end

  describe '#unsnooze_todos' do
    let_it_be(:todo1) { create(:todo, :pending, user: user, snoozed_until: 1.day.from_now) }
    let_it_be(:todo2) { create(:todo, :pending, user: user, snoozed_until: nil) }
    let(:todos) { Todo.where(id: [todo1.id, todo2.id]) }

    it 'unsnoozes all todos and responds with the updated todo ids', :aggregate_failures do
      response = service.unsnooze_todos(todos)

      expect(todo1.reload.snoozed_until).to be_nil
      expect(todo2.reload.snoozed_until).to be_nil
      expect(response).to match_array [todo1.id, todo2.id]
    end
  end

  describe 'mobile badge sync' do
    let_it_be(:time) { 8.hours.from_now }
    let_it_be_with_reload(:todo) { create(:todo, :pending, user: user) }
    let_it_be_with_reload(:snoozed_todo) { create(:todo, :pending, user: user, snoozed_until: 1.day.from_now) }

    before do
      create(:mobile_device_push_subscription, user: user)
      allow(::Todos::BadgeSyncWorker).to receive(:perform_in)
    end

    it 'schedules a badge re-send when a todo is snoozed' do
      service.snooze_todo(todo, time)

      expect(::Todos::BadgeSyncWorker).to have_received(:perform_in).with(anything, user.id)
    end

    it 'schedules a badge re-send when a snoozed todo is un-snoozed' do
      service.un_snooze_todo(snoozed_todo)

      expect(::Todos::BadgeSyncWorker).to have_received(:perform_in).with(anything, user.id)
    end

    it 'schedules nothing when un-snoozing a todo that is not snoozed' do
      service.un_snooze_todo(todo)

      expect(::Todos::BadgeSyncWorker).not_to have_received(:perform_in)
    end

    it 'schedules once for a bulk snooze and once for a bulk un-snooze' do
      service.snooze_todos(Todo.where(id: [todo.id, snoozed_todo.id]), time)
      service.unsnooze_todos(Todo.where(id: [todo.id, snoozed_todo.id]))

      expect(::Todos::BadgeSyncWorker).to have_received(:perform_in).with(anything, user.id).twice
    end

    it 'does not schedule a badge re-send for a bulk snooze while the feature is off' do
      stub_feature_flags(mobile_push_badge_sync: false)
      todos = Todo.where(id: [todo.id, snoozed_todo.id])

      service.snooze_todos(todos, time)

      expect(::Todos::BadgeSyncWorker).not_to have_received(:perform_in)
    end

    it 'schedules nothing when the update fails' do
      errors = ActiveModel::Errors.new(todo)
      errors.add(:base, 'An error occurred')
      allow(todo).to receive_messages(update: false, errors: errors)

      service.snooze_todo(todo, time)

      expect(::Todos::BadgeSyncWorker).not_to have_received(:perform_in)
    end
  end

  describe 'the cached pending count', :use_clean_rails_memory_store_caching do
    let_it_be_with_reload(:todo) { create(:todo, :pending, user: user) }
    let(:todos) { Todo.id_in([todo.id]) }

    before do
      stub_feature_flags(mobile_push_badge_sync: false)
    end

    it 'updates after a single snooze and unsnooze', :aggregate_failures do
      expect { service.snooze_todo(todo, 1.day.from_now) }
        .to change { user.todos_pending_count }.from(1).to(0)
      expect { service.un_snooze_todo(todo) }
        .to change { user.todos_pending_count }.from(0).to(1)
    end

    it 'updates after a bulk snooze and unsnooze', :aggregate_failures do
      expect { service.snooze_todos(todos, 1.day.from_now) }
        .to change { user.todos_pending_count }.from(1).to(0)
      expect { service.unsnooze_todos(todos) }
        .to change { user.todos_pending_count }.from(0).to(1)
    end

    it 'records replica stickiness before invalidating the count' do
      expect(ApplicationRecord.sticking).to receive(:bulk_stick).with(:user, [user.id]).ordered.and_call_original
      expect(Todos::PendingCountCache).to receive(:delete_for_user_ids).with([user.id]).ordered.and_call_original

      service.snooze_todo(todo, 1.day.from_now)
    end

    it 'recounts when the snooze expires without an explicit unsnooze', :freeze_time, :aggregate_failures do
      snooze_until = 1.hour.from_now

      expect { service.snooze_todo(todo, snooze_until) }
        .to change { user.todos_pending_count }.from(1).to(0)

      travel_to(snooze_until)

      expect(user.todos_pending_count).to eq(1)
    end

    context 'when a bulk update matches no todos' do
      let(:todos) { Todo.none }

      it 'skips sticking, cache invalidation, and badge sync', :aggregate_failures do
        expect(ApplicationRecord.sticking).not_to receive(:bulk_stick)
        expect(Todos::PendingCountCache).not_to receive(:delete_for_user_ids)
        expect(TodoService).not_to receive(:new)

        expect(service.snooze_todos(todos, 1.day.from_now)).to eq([])
      end
    end

    context 'when updated todo IDs no longer resolve to any users' do
      let(:todos) { Todo.none }

      before do
        allow(todos).to receive(:batch_update).and_return([non_existing_record_id])
      end

      it 'skips sticking, cache invalidation, and badge sync', :aggregate_failures do
        expect(ApplicationRecord.sticking).not_to receive(:bulk_stick)
        expect(Todos::PendingCountCache).not_to receive(:delete_for_user_ids)
        expect(TodoService).not_to receive(:new)

        expect(service.snooze_todos(todos, 1.day.from_now)).to eq([non_existing_record_id])
      end
    end
  end
end
