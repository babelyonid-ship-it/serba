# frozen_string_literal: true

module EE
  module Ci
    module ProcessBuildService
      extend ::Gitlab::Utils::Override

      override :process
      def process(processable)
        if should_block_processable?(processable)
          # To populate the deployment job as manually executable (i.e. `Ci::Build#playable?`),
          # we have to set `manual` to `ci_builds.when` as well as `ci_builds.status`.
          processable.when = 'manual'
          return processable.actionize!
        end

        super
      end

      override :enqueue
      def enqueue(processable)
        return processable.drop!(:protected_environment_failure) if protected_environment_denies?(processable)

        super
      end

      private

      def protected_environment_denies?(processable)
        environment = processable.persisted_environment
        return true if environment.try(:protected_from?, processable.user)
        return false unless environment.try(:protected?) && processable.user.composite_identity_enforced?

        # Composite identity jobs deploy for both principals. A missing scoped user denies.
        environment.protected_from?(processable.scoped_user)
      end

      def should_block_processable?(processable)
        if processable.project.prevent_blocking_non_deployment_jobs?
          processable.deployment_job? && processable.persisted_environment.try(:needs_approval?)
        else
          processable.persisted_environment.try(:needs_approval?)
        end
      end
    end
  end
end
