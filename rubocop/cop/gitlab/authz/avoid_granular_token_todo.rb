# frozen_string_literal: true

module RuboCop
  module Cop
    module Gitlab
      module Authz
        # Flags a `todo:` marker in a REST endpoint's `route_setting :authorization`.
        #
        # The marker turns away every granular token until the endpoint gets a
        # permission, and nothing brings anyone back to it. Decide when the endpoint
        # is added. When the decision has to wait, disable this cop on the line with
        # a link to an open work item that tracks it, so the Authorization team sees it.
        #
        # @example
        #   # bad
        #   route_setting :authorization, todo: 'https://gitlab.com/gitlab-org/gitlab/-/work_items/1'
        #
        #   # good
        #   route_setting :authorization, permissions: :read_widget, boundary_type: :project
        #   route_setting :authorization, skip_granular_token_authorization: :public_endpoint
        #
        #   # good, when the decision has to wait: disable this cop on the line,
        #   # with a link to the work item as the reason
        #   route_setting :authorization, todo: true
        class AvoidGranularTokenTodo < RuboCop::Cop::Base
          MSG = 'Decide how granular tokens authorize this endpoint: declare `permissions:` with a boundary, ' \
            'or a `skip_granular_token_authorization:` reason. If the decision has to wait, use `todo: true` and ' \
            'disable this cop with a link to an open work item that tracks it. See https://docs.gitlab.com/' \
            'development/permissions/granular_access/rest_api_implementation_guide/' \
            '#deferring-granular-token-authorization'

          RESTRICT_ON_SEND = %i[route_setting].freeze

          # @!method authorization_todo(node)
          def_node_matcher :authorization_todo, <<~PATTERN
            (send nil? :route_setting (sym :authorization) (hash <$(pair (sym :todo) _) ...>))
          PATTERN

          # rubocop:disable InternalAffairs/OnSendWithoutOnCSend -- `route_setting` has no receiver
          def on_send(node)
            authorization_todo(node) { |pair| add_offense(pair) }
          end
          # rubocop:enable InternalAffairs/OnSendWithoutOnCSend
        end
      end
    end
  end
end
