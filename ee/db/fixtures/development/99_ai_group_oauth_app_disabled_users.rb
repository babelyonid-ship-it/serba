# frozen_string_literal: true

# Nothing else writes to this table yet. This fixture gives
# db:migrate:multi-version-upgrade a row to exercise.
Gitlab::Seeder.quiet do
  member = GroupMember.connected_to_user.joins(:group).merge(Group.top_level).order(:id).first

  if member
    Ai::GroupOauthAppDisabledUser.find_or_create_by!(group_id: member.source_id, user_id: member.user_id)
    print '.'
  end
end
