# frozen_string_literal: true

module MergeRequests
  class ResolveTodosService
    include BaseServiceUtility

    def initialize(merge_request, user)
      @merge_request = merge_request
      @user = user
    end

    def async_execute
      todo_user = todo_service.user_to_resolve_todos_for(user)

      MergeRequests::ResolveTodosWorker.perform_async(merge_request.id, todo_user.id)
    end

    def execute
      todo_service.resolve_todos_for_target(merge_request, user)
    end

    private

    attr_reader :merge_request, :user
  end
end
