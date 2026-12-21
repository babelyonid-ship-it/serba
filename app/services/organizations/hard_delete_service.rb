# frozen_string_literal: true

module Organizations
  class HardDeleteService
    include BaseServiceUtility
    include ::Gitlab::Loggable
    include ::Gitlab::HandlesRemovalOf

    # Deleted by EE. Without EE the tables stay empty.
    handles_removal_of :workforce_hierarchies, :workforce_people, :workforce_units, :workforce_unit_memberships,
      :workforce_hierarchy_sync_defects, by: :delete_workforce_records
    handles_removal_of :ai_model_instance_boundaries, by: :delete_model_boundaries
    handles_removal_of :organization_linked_groups, by: :delete_linked_groups
    handles_removal_of :organization_users, by: :delete_organization_users

    def initialize(organization, current_user:)
      @organization = organization
      @current_user = current_user
    end

    def async_execute
      return error(_('Insufficient permissions')) unless authorized?
      return error(_('Organization must be soft-deleted first')) unless organization.soft_deleted?

      users_error = homed_users_error
      return error(users_error) if users_error

      mark_deletion_in_progress

      job_id = enqueue_hard_delete_worker
      return error(_('Failed to schedule organization deletion')) unless job_id

      log_scheduling(job_id)

      ServiceResponse.success(payload: { organization: organization })
    end

    def execute
      return error(_('Insufficient permissions')) unless authorized?

      unless organization.soft_deleted? || organization.deletion_in_progress?
        return error(_('Organization must be soft-deleted first'))
      end

      users_error = homed_users_error
      if users_error
        # The worker path can reach this after #async_execute already transitioned the
        # organization, so roll the state back instead of leaving it stuck.
        abort_hard_deletion_safely

        return error(users_error)
      end

      mark_deletion_in_progress

      organization_destroy

      ServiceResponse.success(payload: { organization: organization })
    end

    private

    attr_reader :organization, :current_user

    # Overridden in EE
    def before_organization_destroy; end

    def delete_linked_groups
      ::Organizations::LinkedGroup.delete_for_organization(organization)
    end

    # @note organization_users.organization_id is ON DELETE RESTRICT, so these go before destroy!.
    def delete_organization_users
      ::Organizations::OrganizationUser.delete_for_organization(organization)
    end

    def mark_deletion_in_progress
      return if organization.deletion_in_progress?

      organization.hard_delete!(transition_user: current_user)
    end

    def organization_destroy
      organization_path = organization.full_path
      before_organization_destroy

      # One transaction: if destroy! fails (last organization, the cells claim lease, a user homed
      # meanwhile), the memberships and linked groups come back, so the organization keeps its owners.
      # Records removed by before_organization_destroy, such as EE workforce data, are not restored.
      ::Organizations::Organization.transaction do
        delete_linked_groups
        ::Organizations::OrganizationUser.without_home_organization_check { delete_organization_users }

        organization.destroy!
      end

      log_event(organization_path)
    rescue StandardError => e
      abort_hard_deletion_safely
      log_failure('Organization hard deletion failed', e)
      raise
    end

    # @note users.organization_id has no ON DELETE action, so any homed user, internal or not, would make
    #   destroy! fail. Internal accounts get their own message because an administrator cannot move
    #   them: https://gitlab.com/gitlab-org/gitlab/-/work_items/627708
    def homed_users_error
      homed_users = User.in_organization(organization)
      return unless homed_users.exists?

      if homed_users.non_internal.exists?
        _('Organization has users that must be transferred or deleted first')
      else
        _('Organization has internal users that prevent its deletion')
      end
    end

    # Returns the Sidekiq job id, or nil if the enqueue failed. On failure the state
    # transition triggered by #async_execute is rolled back so the organization does
    # not get stuck in deletion_in_progress with no worker scheduled.
    def enqueue_hard_delete_worker
      Organizations::HardDeleteWorker.perform_async(organization.id, current_user.id)
    rescue StandardError => e
      abort_hard_deletion_safely
      log_failure('Organization hard deletion enqueue failed', e)
      nil
    end

    # Wraps the abort transition so a failure inside the rescue block cannot replace
    # the original error in flight.
    def abort_hard_deletion_safely
      return unless organization.deletion_in_progress?

      organization.abort_hard_deletion!(transition_user: current_user)
    rescue StandardError => rollback_error
      log_failure('Organization hard deletion rollback failed', rollback_error)
    end

    def authorized?
      Ability.allowed?(current_user, :delete_organization, organization)
    end

    def error(message)
      ServiceResponse.error(message: message, payload: { organization: nil })
    end

    def log_scheduling(job_id)
      log_info(log_payload('Organization hard deletion scheduled', job_id: job_id))
    end

    def log_event(organization_path)
      log_info(log_payload('Organization hard deleted', organization_path: organization_path))
    end

    def log_failure(message, error)
      log_error(log_payload(
        message,
        error_class: error.class.name,
        error_message: error.message
      ))
    end

    def log_payload(message, **extras)
      build_structured_payload(
        message: message,
        Labkit::Fields::GL_USER_ID => current_user.id,
        Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
        organization_path: organization.full_path,
        **extras
      )
    end
  end
end

Organizations::HardDeleteService.prepend_mod
