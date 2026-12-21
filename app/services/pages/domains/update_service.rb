# frozen_string_literal: true

module Pages
  module Domains
    class UpdateService < BaseService
      def execute(domain)
        return unless authorized?

        return false unless domain.update(params)

        log_audit_event(domain, 'updated')

        true
      end

      private

      def authorized?
        Ability.allowed?(current_user, :update_pages, project)
      end
    end
  end
end
