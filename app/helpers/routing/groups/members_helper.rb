# frozen_string_literal: true

module Routing
  module Groups
    module MembersHelper
      def group_members_url(group, *args)
        group_group_members_url(group, *args)
      end

      def group_member_path(group_member, *_args)
        group_group_member_path(group_member.source, group_member)
      end

      def request_access_group_members_path(group, *_args)
        request_access_group_group_members_path(group)
      end

      def leave_group_members_path(group, *_args)
        leave_group_group_members_path(group)
      end
    end
  end
end
