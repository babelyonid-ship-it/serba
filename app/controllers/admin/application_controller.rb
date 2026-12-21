# frozen_string_literal: true

# Provides a base class for Admin controllers to subclass
#
# Automatically sets the layout and ensures an administrator is logged in
class Admin::ApplicationController < ApplicationController
  include EnforcesAdminAuthentication
  include EnforcesStepUpAuthentication

  layout 'admin'

  helper_method :cohorts_tab_available?

  private

  def cohorts_tab_available?
    true
  end

  # @note Call this instead of `Current.organization` in instance admin controllers.
  # @todo Delete this note once a cop enforces it: https://gitlab.com/gitlab-org/gitlab/-/issues/646006
  def admin_current_organization
    return Current.organization if Current.organization_assigned

    # rubocop:disable Gitlab/PreventOrganizationFirst -- Self-managed instances have a single organization
    Organizations::Organization.first
    # rubocop:enable Gitlab/PreventOrganizationFirst
  end
end

Admin::ApplicationController.prepend_mod_with('Admin::ApplicationController')
