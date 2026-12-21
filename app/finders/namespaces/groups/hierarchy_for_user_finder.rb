# frozen_string_literal: true

module Namespaces
  module Groups
    class HierarchyForUserFinder
      def initialize(group, user)
        @group = group
        @user = user
      end

      # rubocop: disable CodeReuse/Finder -- reuses GroupsFinder so its CE, EE and admin visibility rules stay in step
      def execute
        user_groups = ::GroupsFinder.new(user).execute.without_order
        group.self_and_hierarchy.without_order.id_in(user_groups)
      end
      # rubocop: enable CodeReuse/Finder

      private

      attr_reader :group, :user
    end
  end
end
