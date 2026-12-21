# frozen_string_literal: true

module Ai
  module ToolRules
    class McpGovernance
      include ::Gitlab::Utils::StrongMemoize

      def self.enabled_anywhere?
        # rubocop:disable Gitlab/AvoidFeatureGet -- the actor is not known until containers are resolved; Flipper's cached state is the cheap way to skip that work
        Feature.enabled?(:duo_mcp_server_governance_rule_enforcement, :instance) ||
          !Feature.get(:duo_mcp_server_governance_rule_enforcement).off?
        # rubocop:enable Gitlab/AvoidFeatureGet
      end

      def self.governs?(container)
        Feature.enabled?(:duo_mcp_server_governance_rule_enforcement, container.root_ancestor)
      end

      def self.container_readable?(container, current_user)
        ability = container.is_a?(::Project) ? :read_project : :read_group

        ::Ability.allowed?(current_user, ability, container)
      end

      def self.check_denied(containers:, tool_name:, current_user:, access_token:)
        readable = Array(containers).select { |container| container_readable?(container, current_user) }
        governed = readable.select { |container| governs?(container) }
        paying_groups = governed_paying_groups(readable, current_user)
        return if governed.empty? && paying_groups.empty?

        surface = ::Ai::ToolRules::McpCallerSurface.for(access_token, current_user)
        governance = [
          new(governed, surface: surface),
          new(paying_groups, include_projects: false, surface: surface)
        ].find { |candidate| candidate.permission_for(tool_name) == ::Ai::ToolRules::Permissions::DENY }
        return { denied: false } unless governance
        return { denied: true, refused: true } if ::Ai::ToolRules::GovernanceSurface.refused?(surface)

        { denied: true, denied_by: readable_denier(governance.denied_by(tool_name), current_user) }
      end

      def initialize(containers, include_projects: true, surface: ::Ai::ToolRules::GovernanceSurface::LOCAL)
        @containers = Array(containers).compact.uniq
        @include_projects = include_projects
        @surface = surface
      end

      def permission_for(tool_name)
        most_restrictive(verdicts_for(tool_name).map(&:first))
      end

      def explicit_permission_for(tool_name)
        verdicts = containers.flat_map do |container|
          verdicts_in(container) { |service| service.explicit_permission_for(tool_name) }
        end

        most_restrictive(verdicts.map(&:first))
      end

      def denied_by(tool_name)
        verdicts_for(tool_name).find { |permission, _| permission == Permissions::DENY }&.last
      end

      def self.governed_paying_groups(containers, current_user)
        containers.uniq(&:root_ancestor)
          .filter_map { |container| ::Ai::ToolRules::PayingGroup.for(user: current_user, container: container) }
          .uniq.select { |group| governs?(group) }
      end
      private_class_method :governed_paying_groups

      def self.readable_denier(container, current_user)
        return unless container && container_readable?(container, current_user)

        container.full_path
      end
      private_class_method :readable_denier

      private

      attr_reader :containers, :include_projects, :surface

      def verdicts_for(tool_name)
        strong_memoize_with(:verdicts_for, tool_name) do
          containers.flat_map do |container|
            verdicts_in(container) { |service| service.permission_for(tool_name) }
          end
        end
      end

      def verdicts_in(container, &lookup)
        return [] unless self.class.governs?(container)
        return [[Permissions::DENY, container]] if ::Ai::ToolRules::GovernanceSurface.refused?(surface)

        own = [[yield(resolution_service_for(container)), container]]
        return own unless container.is_a?(::Group) && include_projects

        own + project_verdicts_under(container, &lookup)
      end

      def project_verdicts_under(group)
        ruled_projects_in(group).map do |project|
          [yield(resolution_service_for(project)), project]
        end
      end

      def ruled_projects_in(group)
        projects_with_rules(group.root_ancestor).select do |project|
          project.namespace.traversal_ids.include?(group.id)
        end
      end

      def projects_with_rules(root)
        strong_memoize_with(:projects_with_rules, root) do
          ::Ai::ToolRule.projects_for(rules_in(root))
        end
      end

      def resolution_service_for(container)
        namespace = container.root_ancestor
        project = container if container.is_a?(::Project)

        strong_memoize_with(:resolution_service_for, namespace, project) do
          ::Ai::ToolRules::ResolutionService.new(
            namespace: namespace,
            project: project,
            surface: surface_in(namespace),
            rules: rules_in(namespace)
          )
        end
      end

      def surface_in(root)
        case surface
        when ::Ai::ToolRules::GovernanceSurface::BACKGROUND
          return surface if Feature.enabled?(:duo_workflow_background_tool_governance, root)
        when ::Ai::ToolRules::GovernanceSurface::MESSAGING
          return surface if ::Ai::ToolRules::GovernanceSurface.messaging_surface_enabled?(root)
        else
          return surface
        end

        :ambient
      end

      def rules_in(root)
        strong_memoize_with(:rules_in, root) do
          if group_named_under?(root)
            ::Ai::ToolRule.within_namespace(root.id).to_a
          else
            ::Ai::ToolRule.for_namespace_and_projects(root.id, project_ids_under(root)).to_a
          end
        end
      end

      def group_named_under?(root)
        include_projects && containers.any? { |container| container.is_a?(::Group) && container.root_ancestor == root }
      end

      def project_ids_under(root)
        containers.select { |container| container.is_a?(::Project) && container.root_ancestor == root }.map(&:id)
      end

      def most_restrictive(verdicts)
        verdicts.compact.max_by { |permission| restrictiveness.fetch(permission.to_s, -1) }
      end

      def restrictiveness
        ::Ai::ToolRules::Permissions::RESTRICTIVENESS
      end
    end
  end
end
