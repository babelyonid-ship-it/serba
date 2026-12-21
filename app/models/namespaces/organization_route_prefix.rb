# frozen_string_literal: true

module Namespaces
  # A root created in a non-default organization stores its route path as
  # `o/<org>/<path>`, so that is its URL and no organization lookup is needed
  # to build it. Children inherit the prefix through the parent path. See
  # https://gitlab.com/gitlab-org/gitlab/-/work_items/632163.
  class OrganizationRoutePrefix
    def self.for_organization(organization)
      return unless organization&.scoped_paths?
      return unless Feature.enabled?(:organization_scoped_route_paths, organization, type: :gitlab_com_derisk)

      "#{Gitlab::PathRegex::ORGANIZATION_ROUTE_SCOPE}/#{organization.path}"
    end

    def initialize(routable)
      @routable = routable
    end

    # @note The stored route is the marker: an existing root keeps its prefix state
    #   across renames and organization changes, so its URL never changes. Only
    #   a new root, or a subgroup promoted to root, is decided here.
    def prefix
      return unless routable.is_a?(::Group) && routable.parent_id.nil?

      stored_route_path = routable.route&.path_in_database
      if stored_route_path && !routable.parent_id_changed?
        return ::Gitlab::Routing::OrganizationsHelper.route_path_prefix(stored_route_path)
      end

      self.class.for_organization(routable.organization)
    end

    private

    attr_reader :routable
  end
end
