# frozen_string_literal: true

module API
  module Entities
    class UserDetailsWithAdmin < UserWithAdmin
      include Users::BioHtml
      include Users::LocalTimeIso8601

      expose :highest_role, documentation: { type: 'Integer' }
      expose :current_sign_in_ip, documentation: { type: 'String' }
      expose :last_sign_in_ip, documentation: { type: 'String' }
      expose :sign_in_count, documentation: { type: 'Integer' }
    end
  end
end

API::Entities::UserDetailsWithAdmin.prepend_mod_with('API::Entities::UserDetailsWithAdmin')
