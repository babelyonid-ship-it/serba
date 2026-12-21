# frozen_string_literal: true

module API
  module Helpers
    module WorkItems
      # Active authorization checks for the work item REST endpoints: the feature flag gate and the
      # :read_work_item check. Both go away with the work_item_rest_api flag
      # (rollout: gitlab-org/gitlab#588874).
      #
      # The development sub-endpoints deliberately authorize per resource type (MergeRequestsFinder in
      # SQL, bulk Ability helpers, or the source service) rather than through a shared row filter here.
      module Authorization
        extend ::Gitlab::Utils::Override

        def check_work_item_rest_api_feature_flag!
          return if Feature.enabled?(:work_item_rest_api, current_user)

          # Flag-gated endpoints must 404 (not 403) while the flag is off, so the response does
          # not disclose that the endpoint exists.
          not_found!
        end

        # @note Invariant prologue for every work-item-scoped read path, so the feature flag gate and the
        #   authorization check can't drift apart between the endpoints that need both. A denied read is a 404
        #   like the show endpoint, so the response does not confirm that the work item exists.
        def authorize_work_item_feature!(work_item)
          check_work_item_rest_api_feature_flag!
          not_found!('Work Item') unless Ability.allowed?(current_user, :read_work_item, work_item)
        end

        override :build_boundary
        def build_boundary(boundary_type, boundary_param = nil)
          boundary = super
          boundary if boundary.nil? || readable_container?(boundary.boundary)
        end

        override :namespace_path_boundary
        def namespace_path_boundary
          container = super
          container if readable_container?(container)
        end

        # @note A project or group the caller cannot read gets no boundary, so the token check answers like a
        #   missing path instead of confirming it exists. Asked of the container the handler authorizes, before
        #   a list boundary is widened to the root ancestor, so widening never skips enforcement.
        def readable_container?(container)
          return true unless container.is_a?(::Project) || container.is_a?(::Group)

          Ability.allowed?(initial_current_user, :read_boundary, container)
        end
      end
    end
  end
end
