# frozen_string_literal: true

module Users
  class UpdateTodoCountCacheService < BaseService
    QUERY_BATCH_SIZE = 10

    attr_reader :users

    # @note Takes Users or User IDs. Users skip the query for their home Organization IDs.
    def initialize(users)
      @users = users
    end

    def execute
      records, ids = users.partition { |user| user.is_a?(User) }
      user_ids = users.map { |user| user.is_a?(User) ? user.id : user }
      organization_ids = records.to_h { |user| [user.id, user.organization_id] }
        .merge(Todos::PendingCountCache.organization_ids_by_user_id(ids))
      isolated_organization_ids = Todos::PendingCountCache.isolated_organization_ids_by_user_id(organization_ids)

      user_ids.each_slice(QUERY_BATCH_SIZE) do |user_ids_batch|
        write_counts(Todo, user_ids_batch)
        update_isolated_counts(isolated_organization_ids.slice(*user_ids_batch))
      end

      # A count cached while the Organization was isolated would otherwise outlive writes after it no longer is.
      Todos::PendingCountCache.delete_organization_keys_for(organization_ids.except(*isolated_organization_ids.keys))
      nil
    end

    private

    # @note Isolated users read a count filtered to their Organization, so they get it under its own key.
    def update_isolated_counts(isolated_organization_ids)
      isolated_organization_ids
        .group_by { |_user_id, organization_id| organization_id }
        .each do |organization_id, users|
          write_counts(Todo.for_organization(organization_id), users.map(&:first), organization_id)
        end

      nil
    end

    def write_counts(todos, user_ids, organization_id = nil)
      bounded_ids = user_ids.select { |id| Todo.bounded_pending_count?(User.actor_from_id(id)) }
      snooze_expiries = Todos::PendingCountCache.snooze_expiries(todos, bounded_ids)
      todo_counts = todos.pending_count_by_user_id(user_ids)

      user_ids.each do |user_id|
        Rails.cache.write(Todos::PendingCountCache.key(user_id, organization_id), todo_counts.fetch(user_id, 0),
          expires_in: Todos::PendingCountCache.expires_in(snooze_expiries[user_id]))
      end
    end
  end
end
