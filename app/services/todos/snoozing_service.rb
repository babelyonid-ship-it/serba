# frozen_string_literal: true

# SnoozingService class
#
# Used for snoozing/un-snoozing todos
#
# Ex.
#   Todos::SnoozingService.new.snooze_todo(todo, 1.day.from_now)
#
# A snoozed todo leaves the pending count (the pending scope is
# `not_snoozed`) and an un-snoozed one re-enters it.
module Todos
  class SnoozingService
    def snooze_todo(todo, snooze_until)
      if todo.update(snoozed_until: snooze_until)
        refresh_pending_counts([todo.user_id])
        ServiceResponse.success(payload: { todo: todo })
      else
        ServiceResponse.error(message: todo.errors.full_messages)
      end
    end

    def un_snooze_todo(todo)
      if todo.snoozed_until.nil?
        ServiceResponse.success(payload: { todo: todo })
      elsif todo.update(snoozed_until: nil)
        refresh_pending_counts([todo.user_id])
        ServiceResponse.success(payload: { todo: todo })
      else
        ServiceResponse.error(message: todo.errors.full_messages)
      end
    end

    def snooze_todos(todos, snooze_until)
      todos.batch_update(snoozed_until: snooze_until).tap { |ids| refresh_pending_counts_for(ids) }
    end

    def unsnooze_todos(todos)
      todos.batch_update(snoozed_until: nil).tap { |ids| refresh_pending_counts_for(ids) }
    end

    private

    def refresh_pending_counts(user_ids)
      return if user_ids.empty?

      Todo.current_transaction.after_commit do
        ApplicationRecord.sticking.bulk_stick(:user, user_ids)
        PendingCountCache.delete_for_user_ids(user_ids)
      end

      ::TodoService.new.enqueue_badge_sync(user_ids)
    end

    def refresh_pending_counts_for(todo_ids)
      return if todo_ids.empty?

      refresh_pending_counts(Todo.id_in(todo_ids).distinct_user_ids)
    end
  end
end
