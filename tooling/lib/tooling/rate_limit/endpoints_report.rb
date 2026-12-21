# frozen_string_literal: true

require 'csv'
require 'prism'

module Tooling
  module RateLimit
    # Lists every endpoint in Gitlab::RequestEndpoints with the specific rate
    # limits that can apply to it. It reads the code and the route table, not
    # traffic.
    #
    #   arl:<key>   an ApplicationRateLimiter key the endpoint's code can reach
    #   rack:<rule> a Labkit request rule whose path matchers match the route
    #   plan:<rule> the same, for a GitLab.com plan rule
    class EndpointsReport
      HEADERS = %w[endpoint_id feature_category specific_limits mode].freeze

      KNOWN_LIMITS = <<~TEXT
        Known limits:
        - Limits called from services, models or workers can be missing.
        - GraphQL is one endpoint, GraphqlController#execute, with every limit a resolver, mutation or field extension uses.
        - A limit is listed when the endpoint's code can reach it, not when every request is counted.
        - depends_on_request: the only specific limits also need a param, a token or a project setting.
        - A row can list a key deeper than the depth limit when a shared method was walked first for another endpoint.
        - Feature flags and admin settings come from the instance that runs the task, so output can differ between instances.
      TEXT

      # Facts a route decides. Rack rules are matched on these alone.
      PATH_FACTS = %i[
        path method web_or_frontend packages_api dependency_proxy git_http_non_lfs protected_path deprecated
      ].freeze
      # Facts that decide who is counted, or whether a rule is on, not which endpoint.
      GATE_FACTS = %i[
        requester_id requester_type requester_plan runner_id frontend bypass verified_geo_request
        unauthenticated_limits_active unauthenticated_enforced expired_oauth_token_enforced system_load_active
        anonymous_graphql_limits_active anonymous_graphql_enforced
      ].freeze
      GATE_FACT_PATTERN = /\A(setting_|enforce_|plan_limits_|mcp_sustained_limits_)/
      # A true match on these means the request is /api/graphql, with a flag on.
      GRAPHQL_FACTS = %i[anonymous_graphql_limits_active anonymous_graphql_enforced].freeze
      # Path facts that also read a request param.
      PARAM_PATH_FACTS = %i[deprecated].freeze
      # Facts a route cannot decide.
      REQUEST_FACTS = %i[
        aid expired_oauth_token_id target_namespace_plan runner_jobs
        unauthenticated_git_http_project authenticated_git_http_project authenticated_git_lfs_project
      ].freeze
      # Their path matcher is the whole API, so they are as generic as the web rules.
      GENERIC_RULES = %w[unauthenticated_api authenticated_api].freeze

      MAX_DEPTH = 5
      LIMITER_CALL = /\A(?!execute_without_rate_limiting).*(rate_limit|throttl|peek)/
      # Throttles a cache write inside pagination, never the request.
      NON_REQUEST_KEYS = %i[offset_pagination_count_cache_write].freeze
      # The limiter itself, where the key is always a variable.
      LIMITER_FILES = %w[
        lib/gitlab/application_rate_limiter.rb app/controllers/concerns/check_rate_limit.rb
        lib/api/helpers/rate_limiter.rb app/services/concerns/rate_limited_service.rb
      ].freeze
      CALLBACK_KINDS = %i[before around].freeze
      BODY_NODES = [Prism::DefNode, Prism::BlockNode, Prism::LambdaNode].freeze
      SUPER_NODES = [Prism::SuperNode, Prism::ForwardingSuperNode].freeze

      # Stands in for the controller when evaluating callback conditions.
      ActionStub = Struct.new(:action_name) do
        def raise_on_missing_callback_actions
          false
        end
      end

      def initialize
        @trees = {}
        @nodes = {}
        @memo = {}
        @prunes = 0
        @dynamic_call_sites = Set.new
      end

      def rows
        @rows ||= build_rows
      end

      def to_csv
        CSV.generate do |csv|
          csv << HEADERS
          rows.each { |row| csv << row.values_at(*HEADERS.map(&:to_sym)) }
        end
      end

      def summary
        modes = rows.map { |row| row.fetch(:mode) }.tally
        reached = rows.flat_map { |row| row[:specific_limits].split(';') }.grep(/\Aarl:/)
          .map { |limit| limit.delete_prefix('arl:').to_sym }

        <<~TEXT
          Endpoints: #{rows.size}
          #{modes.sort.map { |mode, count| "#{mode}: #{count}" }.join("\n")}
          ApplicationRateLimiter keys not tied to any endpoint: #{(limit_keys - reached).size} of #{limit_keys.size}
          Limiter calls whose key is not a literal: #{@dynamic_call_sites.size}

          #{KNOWN_LIMITS}
        TEXT
      end

      # @note Every Labkit request rule that is not generic, with its path matchers.
      def labkit_rules
        @labkit_rules ||= prefixed_rules.filter_map do |name, rule|
          kind = rule_kind(rule)
          next if kind == :generic

          { name: name, kind: kind, match: rule.match.slice(*PATH_FACTS) }
        end.uniq
      end

      # @note Rules that apply only to GraphQL through a GRAPHQL_FACTS match, which the path match cannot see.
      def graphql_rules
        prefixed_rules.filter_map do |name, rule|
          name if rule.match.slice(*GRAPHQL_FACTS).values.any? { |matcher| positive?(matcher) }
        end.uniq
      end

      # @raise [ArgumentError] when the rule matches a fact none of the fact lists name
      def rule_kind(rule)
        unknown = rule.match.keys - PATH_FACTS - GATE_FACTS - REQUEST_FACTS
        unknown.reject! { |fact| fact.match?(GATE_FACT_PATTERN) }
        raise ArgumentError, "Rule #{rule.name} matches facts the report does not classify: #{unknown}" if unknown.any?

        return :generic if GENERIC_RULES.include?(rule.name)

        path_matchers = rule.match.slice(*PATH_FACTS).except(:method, :web_or_frontend).values
        return :generic if path_matchers.none? { |matcher| positive?(matcher) }

        rule.match.keys.intersect?(REQUEST_FACTS + PARAM_PATH_FACTS) ? :depends_on_request : :specific
      end

      private

      def prefixed_rules
        @prefixed_rules ||= begin
          plan = ::Gitlab::RateLimit::PlanRules.rules
          plan_names = plan.map(&:name)
          rack = ::Gitlab::RackAttack::LabkitRateLimit::Limiters.all.values.flat_map(&:rules)
            .reject { |rule| plan_names.include?(rule.name) }

          (rack.map { |rule| ['rack', rule] } + plan.map { |rule| ['plan', rule] })
            .reject { |_, rule| rule.action == :skip }
            .map { |prefix, rule| ["#{prefix}:#{rule.name.delete_suffix('_log')}", rule] }
        end
      end

      def build_rows
        rows = Hash.new { |hash, id| hash[id] = { limits: Set.new, request_dependent: Set.new } }

        add_api_rows(rows)
        add_controller_rows(rows)
        rows['GraphqlController#execute'][:limits].merge(graphql_keys.map { |key| "arl:#{key}" } + graphql_rules)

        rows.sort.map do |id, row|
          { endpoint_id: id, feature_category: row[:category], specific_limits: row[:limits].sort.join(';'),
            mode: mode(row) }
        end
      end

      def add_api_rows(rows)
        ::Gitlab::RequestEndpoints.all_api_endpoints.each do |route|
          row = rows[::API::Base.endpoint_id_for_route(route)]
          row[:category] ||= route.app.options[:for].feature_category_for_app(route.app)
          row[:limits].merge(grape_keys(route).map { |key| "arl:#{key}" })
          add_rack_limits(row, route.request_method, sample_path(route.origin, route.requirements, rails: false))
        end
      end

      def add_controller_rows(rows)
        ::Gitlab::RequestEndpoints.all_controller_actions.uniq.each do |controller, action|
          row = rows[controller.endpoint_id_for_action(action)]
          row[:category] ||= controller.feature_category_for_action(action)
          row[:limits].merge(controller_keys(controller, action).map { |key| "arl:#{key}" })

          rails_routes.fetch([controller.controller_path, action.to_s], []).each do |route|
            add_rack_limits(row, route.verb, sample_path(route.path.spec.to_s, route.requirements))
          end
        end
      end

      def mode(row)
        return 'specific' if (row[:limits] - row[:request_dependent]).any?
        return 'depends_on_request' if row[:limits].any?

        'generic_only'
      end

      # @note The facts come from an anonymous request, so only the path facts are used.
      def add_rack_limits(row, verb, path)
        methods = verb.to_s.empty? || verb == '*' ? %w[GET POST] : verb.split('|')

        methods.each do |method|
          env = Rack::MockRequest.env_for(path, method: method)
          facts = ::Gitlab::RackAttack::LabkitRateLimit::ClassifiedRequest.new(env).labkit_facts

          labkit_rules.each do |rule|
            next unless rule[:match].all? { |fact, matcher| matcher.match?(facts[fact]) }

            row[:limits] << rule[:name]
            row[:request_dependent] << rule[:name] if rule[:kind] == :depends_on_request
          end
        end
      end

      def positive?(matcher)
        case matcher.type
        when :re then true
        when :oneOf then !matcher.value.empty?
        when :eq then [false, nil].exclude?(matcher.value)
        when :ne, :nre, :noneOf then false
        when :all then matcher.value.any? { |m| positive?(m) }
        else raise ArgumentError, "Unknown matcher type #{matcher.type.inspect}"
        end
      end

      def rails_routes
        @rails_routes ||= Rails.application.routes.routes.group_by do |route|
          route.required_defaults.values_at(:controller, :action)
        end
      end

      # @note Builds a request path for the route that meets its segment requirements.
      def sample_path(spec, requirements, rails: true)
        path = rails ? spec.dup : spec.delete('\\')
        path.gsub!(/\([^()]*\)/, '') while rails && path.match?(/\([^()]*\)/)
        path.gsub(/([:*])(\w+)/) do
          name = Regexp.last_match(2).to_sym
          requirement = requirements&.dig(name)
          candidates = Regexp.last_match(1) == '*' ? %w[a/b g/p.git x1] : %w[x1 a/b p.git 1]
          candidates = %w[v4] if name == :version

          if requirement.is_a?(Regexp)
            candidates.find { |value| value.match?(/\A(?:#{requirement.source})\z/) } || candidates.first
          else
            candidates.first
          end
        end
      end

      def limit_keys
        @limit_keys ||= ::Gitlab::ApplicationRateLimiter::LabkitAdapter::SupportedRateLimits.rules.keys.to_set -
          NON_REQUEST_KEYS
      end

      def controller_keys(controller, action)
        stub = ActionStub.new(action.to_s)
        locations = controller._process_action_callbacks.filter_map do |callback|
          next unless CALLBACK_KINDS.include?(callback.kind) && callback_applies?(callback, stub)

          filter = callback.filter
          case filter
          when Proc then filter.source_location
          when Symbol then method_location(controller, filter)
          end
        end
        locations << method_location(controller, action)

        locations.compact.each_with_object(Set.new) { |location, keys| keys.merge(keys_at(location, controller)) }
      end

      # @note A condition the stub cannot evaluate counts as passing, so a callback is kept when in doubt.
      def callback_applies?(callback, stub)
        conditions_if = callback.instance_variable_get(:@if)
        conditions_unless = callback.instance_variable_get(:@unless)

        conditions_if.all? { |condition| condition_holds?(condition, stub) } &&
          conditions_unless.none? do |condition|
            condition.is_a?(AbstractController::Callbacks::ActionFilter) && condition.match?(stub)
          end
      end

      def condition_holds?(condition, stub)
        case condition
        when AbstractController::Callbacks::ActionFilter then condition.match?(stub)
        # A lambda with no parameters raises when it is passed the stub.
        when Proc then !!(condition.arity == 0 ? stub.instance_exec(&condition) : stub.instance_exec(stub, &condition))
        else true
        end
      rescue StandardError
        true
      end

      def grape_keys(route)
        endpoint = route.app
        helpers = endpoint.send(:build_helpers) || Module.new # rubocop:disable GitlabSecurity/PublicSend -- private Grape API, no public alternative
        stack = endpoint.inheritable_setting.namespace_stackable
        blocks = %i[befores before_validations after_validations].flat_map { |key| stack[key] }.map(&:source_location)

        [*blocks, endpoint.source&.source_location].compact.each_with_object(Set.new) do |location, keys|
          keys.merge(keys_at(location, helpers))
        end
      end

      # @note GraphQL is one endpoint. A key anywhere in a resolver, mutation or subscription file
      #   that calls a limiter counts, so constants like KEY = :x are caught. A field extension
      #   limits a field with no limiter call in the file, so its key comes from its key: option
      #   or the extension's RATE_LIMIT_KEY.
      def graphql_keys
        Dir[Rails.root.join('{,ee/}app/graphql/**/*.rb')].each_with_object(Set.new) do |file, keys|
          # Not tree(file): that cache would hold every GraphQL AST for the whole run.
          root = Prism.parse_file(file).value
          nodes = all_nodes(root)
          extensions = field_limits(nodes)
          limiter_call = nodes.any? { |node| node.is_a?(Prism::CallNode) && node.name.to_s.match?(LIMITER_CALL) }
          next if extensions.empty? && !limiter_call

          candidates = symbols(root) + extensions.filter_map do |extension|
            extension::RATE_LIMIT_KEY if extension.const_defined?(:RATE_LIMIT_KEY, false)
          end
          keys.merge(candidates.select { |s| limit_keys.include?(s) })
        end
      end

      def field_limits(nodes)
        nodes.grep(Prism::ConstantPathNode).map { |node| constant_name(node).to_s }.grep(/RateLimit\z/).uniq
          .filter_map(&:safe_constantize)
          .select { |value| Class === value && value <= ::Gitlab::Graphql::Limit::FieldCallRateLimit }
      end

      # @note Self calls resolve against context, and calls on a constant against that constant.
      def keys_at(location, context, depth = 0, seen = {})
        return Set.new unless in_repo?(location)
        return prune if depth > MAX_DEPTH

        id = [context, *location]
        return @memo[id] if @memo.key?(id)
        # A revisit at the same depth or deeper has nothing new to find, and on a cycle it is always deeper.
        return prune if seen.fetch(id, MAX_DEPTH + 1) <= depth

        seen[id] = depth
        found = Set.new
        prunes_before = @prunes

        nodes = all_nodes(body_node(*location))
        calls_to_follow(nodes).each do |call|
          hits = limiter_keys(call, location, context)
          found.merge(hits)
          next if hits.any?

          target, target_context = call_target(call, location, context, found)

          if target && in_repo?(target)
            found.merge(keys_at(target, target_context, depth + 1, seen))
          elsif call.name.to_s.match?(LIMITER_CALL) && call.arguments
            @dynamic_call_sites << [location.first, call.location.start_line] unless non_request_key?(call)
          end
        end

        found.merge(super_keys(location, context, nodes, depth, seen))

        # A result cut short by the depth limit or a cycle depends on the path that reached it.
        @memo[id] = found if @prunes == prunes_before
        found
      end

      # @note Leaves out a service built here and run with execute_without_rate_limiting, directly or through a local.
      def calls_to_follow(nodes)
        calls = nodes.grep(Prism::CallNode)
        receivers = calls.select { |call| call.name == :execute_without_rate_limiting }.map(&:receiver)
        locals = receivers.grep(Prism::LocalVariableReadNode).map(&:name)
        assigned = nodes.grep(Prism::LocalVariableWriteNode).select { |write| locals.include?(write.name) }.map(&:value)
        skipped = Set.new.compare_by_identity.merge(receivers + assigned)

        calls.reject { |call| skipped.include?(call) }
      end

      # @note EE prepends its overrides, so a walk starts in the EE body and reaches the CE body only through super.
      def super_keys(location, context, nodes, depth, seen)
        definition = nodes.first
        return Set.new unless definition.is_a?(Prism::DefNode) && method_location(context, definition.name)
        return Set.new unless nodes.any? { |node| SUPER_NODES.any? { |type| node.is_a?(type) } }

        method = context.instance_method(definition.name)
        method = method.super_method until method.nil? || method.source_location == location
        target = method&.super_method&.source_location
        target ? keys_at(target, context, depth + 1, seen) : Set.new
      end

      def prune
        @prunes += 1
        Set.new
      end

      def limiter_keys(call, location, context)
        return [] unless call.name.to_s.match?(LIMITER_CALL)

        hits = symbols(call.arguments).select { |s| limit_keys.include?(s) }
        hits.empty? ? indirect_keys(call, location, context) : hits
      end

      def non_request_key?(call)
        symbols(call.arguments).intersect?(NON_REQUEST_KEYS)
      end

      def call_target(call, location, context, found)
        receiver = call.receiver
        return [method_location(context, call.name), context] if receiver.nil? || receiver.is_a?(Prism::SelfNode)

        klass = const_for(receiver, location, context)
        return built_target(receiver, call, location, context) unless klass
        return [method_location(klass.singleton_class, call.name), klass.singleton_class] unless call.name == :new

        # Services are built, often assigned, then executed: follow #execute.
        scoped = klass.respond_to?(:rate_limiter_scoped_and_keyed) && klass.rate_limiter_scoped_and_keyed
        found << scoped.key if scoped && limit_keys.include?(scoped.key)
        [method_location(klass, :execute), klass]
      end

      # @note Handles Klass.new(...).method calls.
      def built_target(receiver, call, location, context)
        return unless receiver.is_a?(Prism::CallNode) && receiver.name == :new

        klass = const_for(receiver.receiver, location, context)
        [method_location(klass, call.name), klass] if klass
      end

      # @note Reads keys behind a non-literal key argument: a constant, or a method returning a symbol.
      def indirect_keys(call, location, context)
        Array(call.arguments&.arguments).flat_map do |arg|
          values =
            case arg
            when Prism::ConstantReadNode, Prism::ConstantPathNode
              [const_value(arg, location, context)]
            when Prism::CallNode
              target = method_location(context, arg.name) if arg.receiver.nil?
              in_repo?(target) ? symbols(body_node(*target)) : []
            else
              []
            end

          values.flatten.select { |value| Symbol === value && limit_keys.include?(value) }
        end
      end

      def method_location(owner, name)
        return unless owner.method_defined?(name) || owner.private_method_defined?(name)

        owner.instance_method(name).source_location
      end

      def in_repo?(location)
        return false unless location

        file = location.first
        # Gems can be installed under Rails.root, and their code is not the app's.
        file.start_with?(Rails.root.to_s) && !file.start_with?(Bundler.bundle_path.to_s) &&
          LIMITER_FILES.none? { |limiter| file == Rails.root.join(limiter).to_s }
      end

      def tree(file)
        @trees[file] ||= Prism.parse_file(file).value
      end

      def all_nodes(root)
        nodes = []
        queue = [root].compact
        until queue.empty?
          node = queue.shift
          nodes << node
          queue.concat(node.compact_child_nodes)
        end
        nodes
      end

      def body_node(file, line)
        @nodes[file] ||= all_nodes(tree(file))
        candidates = @nodes[file].select do |node|
          node.location.start_line == line && BODY_NODES.any? { |type| node.is_a?(type) }
        end

        candidates.find { |node| node.is_a?(Prism::DefNode) } || candidates.first
      end

      def symbols(node)
        all_nodes(node).grep(Prism::SymbolNode).map { |symbol| symbol.unescaped.to_sym }
      end

      # @note Returns the lexical module nesting at file:line, outermost first.
      def nesting(file, line)
        names = []
        node = tree(file)
        while node
          node = node.compact_child_nodes.find do |child|
            (child.location.start_line..child.location.end_line).cover?(line)
          end
          names << constant_name(node.constant_path) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        end
        names.compact.join('::').split('::')
      end

      def constant_name(node)
        node.full_name if node.respond_to?(:full_name)
      rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
        nil
      end

      def const_value(node, location, context)
        name = constant_name(node)
        return unless name

        [nesting(*location), context.name.to_s.split('::')].lazy.flat_map do |parts|
          parts.size.downto(0).map { |size| [*parts.first(size), name].join('::') }
        end.filter_map(&:safe_constantize).first
      end

      def const_for(node, location, context)
        value = const_value(node, location, context)
        # A constant can hold a BasicObject, which has no is_a?.
        value if Module === value
      end
    end
  end
end
