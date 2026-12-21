# frozen_string_literal: true

# This is a base controller for doorkeeper.
# It adds the `can?` helper used in the views.
module Gitlab
  class BaseDoorkeeperController < BaseActionController
    include EnforcesTwoFactorAuthentication
    include SessionsHelper

    helper_method :can?

    def can?(...)
      Ability.allowed?(...)
    end

    private

    # @note Doorkeeper routes have no organization in the path; used by `set_current_organization`.
    def organization_params
      {}
    end
  end
end
