# frozen_string_literal: true

module Authz
  module GranularScopes
    # Turns scope inputs into unsaved Authz::GranularScope records. The groups and projects
    # a selected_memberships input names by ID are loaded here. It does not persist,
    # deduplicate, or set organization_id.
    class Builder
      ResourceNotAllowedError = Class.new(StandardError)

      # @param inputs [Array<#[]>] one entry per requested scope, read with symbol keys:
      #   :access (Symbol|String), :permissions (Array<String>), and for selected_memberships
      #   :group_ids and :project_ids (Arrays of IDs, either may be missing)
      # @param boundary_rule [#allowed_resource?, #personal_projects_namespace] decides which
      #   resources may become boundaries and which namespace backs personal_projects
      def initialize(inputs, boundary_rule:)
        @inputs = inputs
        @boundary_rule = boundary_rule
      end

      # @return [Array<Authz::GranularScope>] one unsaved scope per boundary, in input order
      # @raise [ResourceNotAllowedError] on an ID that matches no record, or the first resource
      #   the rule refuses
      def build
        inputs.flat_map { |input| build_for(input) }
      end

      private

      attr_reader :inputs, :boundary_rule

      def build_for(input)
        base_attrs = { access: input[:access], permissions: input[:permissions] }

        case input[:access].to_sym
        when GranularScope::Access::SELECTED_MEMBERSHIPS
          load_resources(input).map do |resource|
            GranularScope.new(base_attrs.merge(namespace: namespace_for(resource)))
          end
        when GranularScope::Access::PERSONAL_PROJECTS
          [GranularScope.new(base_attrs.merge(namespace: boundary_rule.personal_projects_namespace))]
        else
          [GranularScope.new(base_attrs)]
        end
      end

      # Groups first, then projects, each with its project_namespace loaded so that
      # Boundary.for(project).namespace runs no query
      def load_resources(input)
        group_ids = Array(input[:group_ids])
        project_ids = Array(input[:project_ids])
        groups = ::Group.id_in(group_ids).to_a
        projects = ::Project.id_in(project_ids).preload(:project_namespace).to_a

        # Refused like an unreadable resource, so the response does not reveal which IDs exist
        raise ResourceNotAllowedError if missing_any?(groups, group_ids) || missing_any?(projects, project_ids)

        groups + projects
      end

      # @note GraphQL and the OAuth application form pass Global ID model_ids, which are strings
      def missing_any?(records, ids)
        (ids.map(&:to_i) - records.map(&:id)).any?
      end

      def namespace_for(resource)
        raise ResourceNotAllowedError unless boundary_rule.allowed_resource?(resource)

        Boundary.for(resource).namespace
      end
    end
  end
end
