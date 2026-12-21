# frozen_string_literal: true

class GroupFinder
  def initialize(current_user)
    @current_user = current_user
  end

  # rubocop: disable CodeReuse/ActiveRecord
  def execute(*params)
    group = Group.find_by(*params)

    return unless Ability.allowed?(@current_user, :read_group, group)

    group
  end
  # rubocop: enable CodeReuse/ActiveRecord
end
