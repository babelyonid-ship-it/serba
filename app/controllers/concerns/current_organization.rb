# frozen_string_literal: true

module CurrentOrganization
  extend ActiveSupport::Concern

  included do
    # Controllers without ApplicationController's RecordNotFound handler (Doorkeeper) would otherwise return 500.
    rescue_from Gitlab::Current::Organization::UnknownOrganizationError do
      head :not_found
    end
  end

  def set_current_organization
    # Resolved unconditionally, even if #organization is already assigned
    # elsewhere, so ::Current.organization_resolver is always usable below.
    ::Current.organization_resolver ||= Gitlab::Current::Organization.new(
      params: organization_params,
      user: current_user,
      rack_env: request.env
    )

    ::Current.organization = ::Current.organization_resolver.organization unless ::Current.organization_assigned

    set_data_context
  end

  # @note Query scoping follows the data context, not `Current.organization`, which
  #   conflates the request's anchor, its fallback value, and its actual data boundary.
  def set_data_context(user: current_user)
    ::Current.data_context = Gitlab::Current::DataContext.new(
      organization: ::Current.organization_resolver.from_request,
      user: user
    )
  end
end
