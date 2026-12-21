# frozen_string_literal: true

module Members
  # Records a `member_invite_accepted` audit event when an email invitation to
  # a group or project is accepted and the invited address becomes a member.
  #
  # Called from `EE::Member#after_accept_invite`, the one point every
  # acceptance path reaches: the invitation link, sign-up, sign-in, email
  # confirmation, OmniAuth sign-up and administrator approval of the user.
  class InviteAcceptedAuditor
    NAME = 'member_invite_accepted'

    def initialize(member)
      @member = member
    end

    def execute
      ::Gitlab::Audit::Auditor.audit(
        name: NAME,
        author: user,
        scope: member.source,
        target: user,
        message: 'Membership invitation accepted',
        additional_details: {
          as: member.human_access_labeled,
          member_id: member.id,
          member_role_id: member.member_role_id,
          member_username: user.username,
          invited_by_id: member.created_by_id,
          invited_by_username: member.created_by&.username
        }
      )
    end

    private

    attr_reader :member

    def user
      member.user
    end
  end
end
