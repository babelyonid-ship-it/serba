# frozen_string_literal: true

module WorkItems
  class ConvertService
    def initialize(work_item, current_user:, work_item_type:, perform_spam_check: false)
      @work_item = work_item
      @current_user = current_user
      @work_item_type = work_item_type
      @perform_spam_check = perform_spam_check
    end

    def execute
      unless Ability.allowed?(current_user, :update_work_item, work_item)
        return error(
          format(_('You are not allowed to change the Work Item type to %{name}.'), name: work_item_type.name),
          reason: :forbidden
        )
      end

      if !work_item_type.can_be_conversion_target? && work_item_type != work_item.work_item_type
        return error(format(_('Work items cannot be converted to %{name}.'), name: work_item_type.name),
          reason: :not_convertible)
      end

      unless Ability.allowed?(current_user, :"create_#{work_item_type.base_type}", work_item)
        return error(
          format(_('You are not allowed to change the Work Item type to %{name}.'), name: work_item_type.name),
          reason: :forbidden
        )
      end

      result = ::WorkItems::UpdateService.new(
        container: work_item.resource_parent,
        current_user: current_user,
        params: { work_item_type: work_item_type },
        perform_spam_check: perform_spam_check
      ).execute(work_item)

      return ServiceResponse.success(payload: { work_item: result[:work_item] }) if result[:status] == :success

      error(Array.wrap(result[:message]), reason: :invalid)
    end

    private

    attr_reader :work_item, :current_user, :work_item_type, :perform_spam_check

    def error(message, reason:)
      ServiceResponse.error(message: message, reason: reason)
    end
  end
end
