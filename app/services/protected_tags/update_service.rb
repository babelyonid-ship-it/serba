# frozen_string_literal: true

module ProtectedTags
  class UpdateService < ::BaseService
    def execute(protected_tag)
      raise Gitlab::Access::AccessDeniedError unless Ability.allowed?(current_user, :update_protected_tag, project)

      update_protected_tag(protected_tag)
      protected_tag
    end

    private

    def update_protected_tag(protected_tag)
      protected_tag.update(params)
    end
  end
end

ProtectedTags::UpdateService.prepend_mod
