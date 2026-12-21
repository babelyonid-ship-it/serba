# frozen_string_literal: true

module Security
  module ScanResultPolicies
    # Answers, once for a batch of projects, the lookups AddApproversToRulesService
    # would otherwise repeat for every project: policy configurations, members
    # and approval rules.
    class AddApproversBatch
      include Gitlab::Utils::StrongMemoize

      APPROVAL_RULES_ATTRIBUTES = AddApproversToRulesService::APPROVAL_RULES_ATTRIBUTES

      def initialize(projects, user_ids)
        @projects = projects
        @user_ids = user_ids
      end

      def configurations_for(project)
        configurations_by_project_id.fetch(project.id, []).select do |configuration|
          strong_memoize_with(:configuration_valid, configuration.id) { configuration.policy_configuration_valid? }
        end
      end

      def usernames_for(project)
        usernames_by_project_id.fetch(project.id, {})
      end

      def project_rules_for(configuration, project)
        strong_memoize_with(:project_rules, configuration.id) { load_project_rules(configuration) }
          .fetch(project.id, {})
      end

      def merge_request_rules_for(configuration, project)
        strong_memoize_with(:merge_request_rules, configuration.id) { load_merge_request_rules(configuration) }
          .fetch(project.id, {})
      end

      private

      attr_reader :projects, :user_ids

      def project_ids
        projects.map(&:id)
      end
      strong_memoize_attr :project_ids

      def configurations_by_project_id
        group_ids_by_project_id = projects.to_h do |project|
          [project.id, Array(project.security_orchestration_policy_configuration_parent_group_ids)]
        end

        configurations = ::Security::OrchestrationPolicyConfiguration
          .for_namespace_and_projects(group_ids_by_project_id.values.flatten.uniq, project_ids)
          .with_project_and_namespace.to_a

        projects.to_h do |project|
          group_ids = group_ids_by_project_id[project.id]

          [project.id, configurations.select do |configuration|
            configuration.project_id == project.id || group_ids.include?(configuration.namespace_id)
          end]
        end
      end
      strong_memoize_attr :configurations_by_project_id

      def usernames_by_project_id
        ProjectAuthorization
          .for_project(project_ids).for_user(user_ids).preload_users
          .each_with_object(Hash.new { |hash, key| hash[key] = {} }) do |authorization, result|
            result[authorization.project_id][authorization.user_id] = authorization.user.username
          end
      end
      strong_memoize_attr :usernames_by_project_id

      def load_project_rules(configuration)
        rules = configuration.approval_project_rules
          .for_project(project_ids).for_policy_index(policy_indexes_naming_users(configuration))
          .select(*APPROVAL_RULES_ATTRIBUTES, :project_id)

        rules_by_project_and_idx(rules, &:project_id)
      end

      def load_merge_request_rules(configuration)
        rules = configuration.approval_merge_request_rules.for_unmerged_merge_requests
          .for_merge_request_project(project_ids).for_policy_index(policy_indexes_naming_users(configuration))
          .select(*APPROVAL_RULES_ATTRIBUTES, 'merge_requests.target_project_id')

        rules_by_project_and_idx(rules, &:target_project_id)
      end

      def rules_by_project_and_idx(rules)
        rules.group_by { |rule| yield(rule) }.transform_values do |project_rules|
          AddApproversToRulesService.rules_by_idx(project_rules)
        end
      end

      # @note Policy scope is not checked, so this is a superset of what any one project needs.
      def policy_indexes_naming_users(configuration)
        usernames = usernames_by_project_id.values.flat_map(&:values)

        configuration.active_scan_result_policies.to_a.filter_map do |policy|
          next unless Array(policy[:actions]).any? { |action| names_any_user?(action, usernames) }

          policy[:policy_index]
        end
      end

      def names_any_user?(action, usernames)
        action[:type] == ::Security::ScanResultPolicy::REQUIRE_APPROVAL &&
          (Array(action[:user_approvers_ids]).intersect?(user_ids) ||
            Array(action[:user_approvers]).intersect?(usernames))
      end
    end
  end
end
