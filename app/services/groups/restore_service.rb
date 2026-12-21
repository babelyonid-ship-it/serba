# frozen_string_literal: true

module Groups
  class RestoreService < ::Namespaces::RestoreBaseService
    private

    RenamingFailedError = Class.new(StandardError)
    DeletionScheduleDestroyingFailedError = Class.new(StandardError)

    def remove_permission
      :remove_group
    end

    def resource_name
      'group'
    end

    def execute_restore
      result = ServiceResponse.success

      resource.transaction do
        rename_resource!
        destroy_deletion_schedule!
      rescue RenamingFailedError
        result = ServiceResponse.error(message: resource.errors.full_messages.to_sentence)
        raise ActiveRecord::Rollback
      rescue DeletionScheduleDestroyingFailedError
        message = ([_('Could not restore the group')] + resource.errors.full_messages).to_sentence
        result = ServiceResponse.error(message: message)
        raise ActiveRecord::Rollback
      end

      result
    end

    def rename_resource!
      successful = ::Groups::UpdateService.new(
        resource,
        current_user,
        { name: updated_value(resource.name), path: updated_value(resource.path) }
      ).execute
      return if successful

      raise RenamingFailedError
    end

    def destroy_deletion_schedule!
      ApplicationRecord.transaction do
        raise DeletionScheduleDestroyingFailedError unless cancel_deletion
        next if resource.deletion_schedule.nil?
        raise DeletionScheduleDestroyingFailedError unless resource.deletion_schedule.destroy
      end
    end

    def parent_deletion_schedule_propagates?
      return false unless resource.parent
      return false unless Feature.enabled?(:namespace_state_propagation_outbox, resource.root_ancestor)

      # A parent restore that commits after the read below would skip the group, which still has its deletion date.
      resource.acquire_state_propagation_lock(resource.traversal_ids.first)

      Group.id_in(resource.parent_id).with_state(:deletion_scheduled).exists?
    end
  end
end

Groups::RestoreService.prepend_mod
