# frozen_string_literal: true

module Ci
  class DestroySecureFileService < BaseService
    def execute(secure_file)
      unless Ability.allowed?(current_user, :admin_secure_files, secure_file.project)
        raise Gitlab::Access::AccessDeniedError
      end

      secure_file.destroy!
    end
  end
end
