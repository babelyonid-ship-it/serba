# frozen_string_literal: true

module Gitlab
  module EventStore
    module Subscriptions
      # A created or transferred project is evaluated right away against the
      # policies on its project.after_create or project.after_transfer trigger.
      # Policies on the scheduled drift-check trigger only see it in the sweep.
      # @todo A group transfer publishes no project event, so the projects that
      #   move with their group are not evaluated here:
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/630154
      # @todo The created event is published before an import runs, so an imported
      #   project is evaluated empty and the import can overwrite what was written:
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/646459
      class GovernSubscriptions < BaseSubscriptions
        def register
          reconciliation_enabled = ->(_event) do
            ::Gitlab::CurrentSettings.policy_store_experiment_enabled? &&
              ::Feature.enabled?(:policy_store_project_reconciliation, :instance)
          end

          store.subscribe ::Govern::PolicyEngine::ProjectReconciliationWorker,
            to: ::Projects::ProjectCreatedEvent, if: reconciliation_enabled
          store.subscribe ::Govern::PolicyEngine::ProjectReconciliationWorker,
            to: ::Projects::ProjectTransferedEvent, if: reconciliation_enabled
        end
      end
    end
  end
end
