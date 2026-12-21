# frozen_string_literal: true

module Members
  # Records the `member_created` and `member_updated` audit events for `Members::CreateService`,
  # `Members::UpdateService` and `Groups::SyncService`, so a manual change and a group sync change record the
  # same details. Callers that change memberships without a person asking for it, such as group sync, pass
  # `additional_details` to say why. `Members::ApproveAccessRequestService` still builds its own
  # `member_created` event.
  class MembershipAuditor
    SYSTEM_AUTHOR_NAME = '(System)'

    def initialize(member, author:, additional_details: {})
      @member = member
      @author = author || ::Gitlab::Audit::UnauthenticatedAuthor.new(name: SYSTEM_AUTHOR_NAME)
      @additional_details = additional_details
    end

    def audit_created
      details = {
        add: 'user_access',
        as: member.human_access_labeled,
        member_id: member.id,
        member_role_id: member.member_role_id,
        expires_at: member.expires_at
      }
      details[:member_username] = member.user.username if member.user
      # An email invitation has no user yet, so the address is the only record of who was invited.
      details[:invite_email] = member.invite_email if member.invite?

      audit(
        name: 'member_created',
        target_details: member.user&.name || member.invite_email || 'Created Member',
        message: 'Membership created',
        details: details
      )
    end

    def audit_updated(old_access_level:, old_expiry:)
      audit(
        name: 'member_updated',
        target_details: member.user&.name || 'Updated Member',
        message: 'Membership updated',
        details: {
          change: 'access_level',
          from: old_access_level,
          to: member.human_access_labeled,
          expiry_from: old_expiry,
          expiry_to: member.expires_at,
          as: member.human_access_labeled,
          member_id: member.id,
          member_role_id: member.member_role_id
        }
      )
    end

    private

    attr_reader :member, :author, :additional_details

    def audit(name:, target_details:, message:, details:)
      audit_context = {
        name: name,
        author: author,
        scope: member.source,
        target: member.user || ::Gitlab::Audit::NullTarget.new,
        target_details: target_details,
        message: message,
        additional_details: details.merge(additional_details)
      }

      ::Gitlab::Audit::Auditor.audit(audit_context)
    end
  end
end
