# frozen_string_literal: true

module ProtectedTags
  class DestroyService < BaseService
    def execute(protected_tag)
      raise Gitlab::Access::AccessDeniedError unless Ability.allowed?(current_user, :delete_protected_tag, project)

      destroy_protected_tag(protected_tag)
    end

    private

    def destroy_protected_tag(protected_tag)
      protected_tag.destroy
    end
  end
end

ProtectedTags::DestroyService.prepend_mod
