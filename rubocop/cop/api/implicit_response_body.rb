# frozen_string_literal: true

module RuboCop
  module Cop
    module API
      # Checks that a route does not end with a call to `status`.
      #
      # Grape sends the value of the last expression of a route as the response body.
      # `status 202` returns `202`, so the client receives `202` as the body,
      # which is not what the OpenAPI spec documents for the route.
      # A trailing literal such as `true` is not flagged: some routes return it on purpose.
      #
      # The cop follows `if`, `case`, `rescue` and `ensure` branches, but not
      # block bodies or explicit `return` values. A `status` computed at run time
      # counts as an offense. Any earlier statement that sets the body (`present`,
      # `present_cached`, `stream`, `sendfile`, `redirect`, `return_no_content`,
      # `destroy_conditionally!`, or `body` with a value) counts, even inside a branch that may not run.
      # A rescue clause does not count the main body: the error may come before it set the body.
      #
      # @example
      #
      #   # bad
      #   post ':id/rebuild' do
      #     RebuildWorker.perform_async(params[:id])
      #     status :accepted
      #   end
      #
      #   # good
      #   post ':id/rebuild' do
      #     RebuildWorker.perform_async(params[:id])
      #     accepted!
      #   end
      class ImplicitResponseBody < RuboCop::Cop::Base
        MSG = 'The last expression of a route becomes the response body. ' \
          'End with `present` or a status helper such as `accepted!` or `no_content!`. ' \
          'https://docs.gitlab.com/development/api_styleguide/#using-http-status-helpers'

        HTTP_METHODS = %i[get post put patch delete route].to_set.freeze

        # 204 and 304 responses have no body, so the value of `status 204` is never sent.
        # @!method implicit_body?(node)
        def_node_matcher :implicit_body?, <<~PATTERN
          {(send nil? :status) (send nil? :status !{(int {204 304}) (sym {:no_content :not_modified})})}
        PATTERN

        # Once `body` or `present` sets the body, Grape ignores the last expression.
        # `body nil` and a bare `body`, `stream` or `sendfile` only read it.
        # The `send_*`, `present_*_file!` and `destroy_conditionally!` helpers in `API::Helpers` set the body.
        # @!method sets_body?(node)
        def_node_search :sets_body?, <<~PATTERN
          {
            (send nil? {
              :present :present_cached :redirect :return_no_content :destroy_conditionally!
              :present_disk_file! :present_carrierwave_file! :send_git_blob :send_git_diff
              :send_git_archive :send_git_archive_head :send_artifacts_entry
              :legacy_send_artifacts_entry :send_git_snapshot
            } ...)
            (send nil? {:stream :sendfile} _ ...)
            (send nil? :body !nil_type? ...)
          }
        PATTERN

        def on_block(node)
          return unless route?(node)

          tail_expressions(node.body).each do |last|
            next unless implicit_body?(last)
            next if body_set_before?(last, node)

            add_offense(last)
          end
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def route?(node)
          node.receiver.nil? && HTTP_METHODS.include?(node.method_name)
        end

        def tail_expressions(node)
          return [] unless node

          case node.type
          when :begin, :kwbegin then tail_expressions(node.children.last)
          when :if then tail_expressions(node.if_branch) + tail_expressions(node.else_branch)
          when :case then branch_tails(node.when_branches, node.else_branch)
          when :case_match then branch_tails(node.in_pattern_branches, node.else_branch)
          when :rescue then rescue_tails(node)
          when :ensure then tail_expressions(node.children.first)
          else [node]
          end
        end

        def branch_tails(branches, else_branch)
          (branches.map(&:body) + [else_branch]).flat_map { |n| tail_expressions(n) }
        end

        def rescue_tails(node)
          main = node.else_branch || node.body
          ([main] + node.resbody_branches.map(&:body)).flat_map { |n| tail_expressions(n) }
        end

        def body_set_before?(node, route)
          current = node
          until current.parent.equal?(route)
            parent = current.parent
            return true if parent.type?(:begin, :kwbegin) && body_set_in?(current.left_siblings)
            return true if rescue_else_after_body?(parent, current)

            current = parent
          end

          false
        end

        def rescue_else_after_body?(parent, node)
          return false unless parent.rescue_type? && node.equal?(parent.else_branch) && parent.body

          body_set_in?([parent.body])
        end

        def body_set_in?(nodes)
          nodes.any? { |sibling| sibling.is_a?(RuboCop::AST::Node) && sets_body?(sibling) }
        end
      end
    end
  end
end
