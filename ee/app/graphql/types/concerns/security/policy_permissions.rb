# frozen_string_literal: true

module Security
  # Security policy abilities live on the group, or on the project of a project namespace, so these
  # fields resolve against that container rather than the namespace itself. Personal namespaces
  # have no policy container and always report `false`.
  module PolicyPermissions
    extend ActiveSupport::Concern
    include ::Gitlab::Utils::StrongMemoize

    SINGLE_NAMESPACE_NOTE = 'Runs several queries for each namespace, so request it for one namespace, not a list.'

    included do
      # `permission_field` rather than `ability_field`: the latter defines a resolver on the class,
      # which would shadow the container-based resolvers below.
      permission_field :create_govern_policy,
        experiment: { milestone: '19.7' },
        description: 'If `true`, the user can create policies in the policy store of this group. ' \
          'Always `false` for projects and personal namespaces. ' \
          "#{SINGLE_NAMESPACE_NOTE}"
      permission_field :create_security_policy,
        experiment: { milestone: '19.7' },
        description: 'If `true`, the user can create security policies for this group or project. ' \
          'Always `false` when a security policy project is assigned directly to this group or project. ' \
          "#{SINGLE_NAMESPACE_NOTE}"
      permission_field :modify_security_policy,
        experiment: { milestone: '19.7' },
        description: 'If `true`, the user can change security policies in the security policy project ' \
          'assigned to this group or project. ' \
          "#{SINGLE_NAMESPACE_NOTE}"
      permission_field :update_security_orchestration_policy_project,
        experiment: { milestone: '19.7' },
        description: 'If `true`, the user can link or unlink the security policy project of this group ' \
          'or project. Always `false` for the compliance and security policy (CSP) group. ' \
          "#{SINGLE_NAMESPACE_NOTE}"
    end

    def create_govern_policy
      policy_container_allowed?(:create_govern_policy)
    end

    def create_security_policy
      policy_container_allowed?(:create_security_policy)
    end

    def modify_security_policy
      policy_container_allowed?(:modify_security_policy)
    end

    # @note Matches SecurityOrchestrationHelper#can_update_security_orchestration_policy_project?,
    #   which excludes the CSP group outside the ability.
    def update_security_orchestration_policy_project
      policy_container_allowed?(:update_security_orchestration_policy_project) &&
        !policy_container.designated_as_csp?
    end

    private

    def policy_container_allowed?(ability)
      return false unless policy_container

      Ability.allowed?(context[:current_user], ability, policy_container)
    end

    def policy_container
      if object.group_namespace?
        object
      elsif object.project_namespace?
        object.project
      end
    end
    strong_memoize_attr :policy_container
  end
end
