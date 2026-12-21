# frozen_string_literal: true

module Ai
  module UserMemory
    # Routing, read, and write operations for per-user AI memory.
    # SaaS: scoped to root namespace. Self-managed: scoped to organization.
    #
    # In a GitLab Duo Agent Platform session, memory is available only in the session's own container, and
    # only when a human is behind the session. The session comes from the caller (`.for_session`) or from a
    # token bound to it (a `duo_workflow:<id>` scope), so the token is required: leaving it out would skip
    # these rules. Without a session, the user is acting directly and keeps the plain container rules, unless
    # it is a composite identity, which gets no memory. An autonomous session (one that can't ask the user)
    # can read memory but not write it, as no user is there to approve.
    class Service
      include ::Gitlab::Utils::StrongMemoize

      def self.version_for(content)
        Digest::SHA256.hexdigest(content.to_s)
      end

      # @note For a caller that already holds the session, so its rules apply whichever token it connected with.
      def self.for_session(user, workflow)
        raise ArgumentError, 'workflow is required' unless workflow

        new(user, access_token: nil, session: workflow)
      end

      def initialize(user, access_token:, session: nil)
        @user = user
        @access_token = access_token
        @session = session
      end

      def access(scope, write: false)
        target = readable_container(scope)
        return refuse(:unavailable) unless target
        return refuse(:autonomous_session) if write && autonomous_session?

        ServiceResponse.success(payload: { container: target })
      end

      def container(scope = nil, write: false)
        access(scope, write: write).payload[:container]
      end

      def writable?(scope)
        access(scope, write: true).success?
      end

      def read(scope = nil)
        find(scope)&.content
      end

      def find(scope = nil)
        return unless ::Feature.enabled?(:duo_user_memory, user)

        target = container(scope)
        return unless target

        find_memory(target)
      end

      # @note Feature flag is enforced here, not only at the caller boundary.
      # @raise [ActiveRecord::StaleObjectError] when `expected_version` doesn't match the stored memory
      def write!(scope, content, expected_version:)
        raise ArgumentError, 'scope is required' unless scope

        unless ::Feature.enabled?(:duo_user_memory, user)
          raise ArgumentError, 'duo_user_memory feature flag is disabled'
        end

        target = container(scope, write: true)
        raise ArgumentError, 'unable to resolve memory container for scope' unless target

        if content.nil?
          relation = scoped_relation(target)

          relation.transaction do
            record = relation.lock.take
            verify_version!(record, expected_version, 'destroy')
            record&.destroy!
          end

          return
        end

        retried = false

        begin
          relation = scoped_relation(target)

          relation.transaction do
            record = relation.lock.find_or_initialize_by({})
            verify_version!(record, expected_version, 'update')
            record.content = content
            record.save!
            record
          end
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
          raise if retried
          raise unless e.is_a?(ActiveRecord::RecordNotUnique) || uniqueness_violation?(e)

          retried = true
          retry
        end
      end

      private

      attr_reader :user, :access_token, :session

      def readable_container(scope)
        return unless ::Feature.enabled?(:duo_user_memory, user)
        # Memory is personal context of a human. A service account or bot must not read back what it saved.
        return unless user.human?
        return unless scope

        target = scope_container(scope)
        target if target && session_allows?(target)
      end

      def refuse(reason)
        ServiceResponse.error(message: 'User memory is not available', reason: reason)
      end

      def scope_container(scope)
        unless ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
          organization = organization_for(scope)
          return unless organization && ::Organizations::OrganizationUser.member?(organization, user)

          return organization
        end

        return unless root_group?(scope) ? root_access_allowed?(scope) : can_read_scope?(scope)

        root = scope.root_ancestor
        return unless ::Ai::UserAuthorizer.for(user).authorized_root_namespace?(root)

        root
      end

      def session_allows?(target)
        # A composite identity with no session can't be pinned to one container.
        return !user.composite_identity_enforced? unless in_session?

        workflow = session_workflow
        return false unless workflow && human_behind?(workflow)
        return false if workflow.metadata_content_retention?

        session_container == target
      end

      def in_session?
        session.present? || ::Ai::DuoWorkflows::WorkflowTokenScope.bound?(token_scopes)
      end

      def session_workflow
        candidate = session || token_workflow

        candidate if candidate && Ability.allowed?(user, :read_duo_workflow, candidate)
      end
      strong_memoize_attr :session_workflow

      def token_workflow
        workflow_id = ::Ai::DuoWorkflows::WorkflowTokenScope.workflow_id_from(token_scopes)
        ::Ai::DuoWorkflows::Workflow.find_by_id(workflow_id) if workflow_id
      end

      def autonomous_session?
        in_session? && !session_workflow.allow_agent_to_request_user
      end

      # @note The human at the root of the session chain must be the user, so a scheduled or system
      #   run, or a chain started by one, gets no memory even when its owner is a human. The same goes
      #   for a functional verification run, which `root_human` still counts as human, at any depth.
      def human_behind?(workflow)
        return false unless workflow.invoked_by?(user)

        caller_context = ::Ai::FlowTriggers::CallerContext.new(parent_workflow: workflow)

        caller_context.root_human == user && !caller_context.root_workflow.triggered_by_verification?
      end

      def session_container
        scope_container(session_workflow.resource_parent)
      end
      strong_memoize_attr :session_container

      def token_scopes
        access_token.respond_to?(:scopes) ? Array(access_token.scopes) : []
      end

      def verify_version!(record, expected_version, attempted_action)
        return if expected_version.nil?
        return if expected_version == self.class.version_for(record&.content)

        raise ActiveRecord::StaleObjectError.new(record, attempted_action)
      end

      def find_memory(target)
        scoped_relation(target).take
      end

      def scoped_relation(target)
        if target.is_a?(::Namespace)
          user.namespace_ai_user_memories.where(namespace: target)
        else
          user.organization_ai_user_memories.where(organization: target)
        end
      end

      def organization_for(scope)
        return scope if scope.is_a?(::Organizations::Organization)

        scope.organization if can_read_scope?(scope)
      end

      def root_group?(scope)
        scope.is_a?(::Group) && scope.root?
      end

      # @note Keeps the SSO and IP restrictions that GroupPolicy applies through read_group.
      def root_access_allowed?(root)
        !::Gitlab::Auth::GroupSaml::SsoEnforcer.access_restricted?(user: user, resource: root) &&
          ::Gitlab::IpRestriction::Enforcer.new(root).allows_current_ip?
      end

      def can_read_scope?(scope)
        case scope
        when ::Project
          !scope.root_ancestor.user_namespace? && Ability.allowed?(user, :read_project, scope)
        when ::Group
          Ability.allowed?(user, :read_group, scope)
        else
          false
        end
      end

      def uniqueness_violation?(error)
        error.is_a?(ActiveRecord::RecordInvalid) &&
          error.record.errors.where(:user_id, :taken).any?
      end
    end
  end
end
