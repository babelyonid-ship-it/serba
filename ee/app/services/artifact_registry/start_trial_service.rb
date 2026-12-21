# frozen_string_literal: true

module ArtifactRegistry
  # Starts the Artifact Registry product trial in CustomersDot. CustomersDot owns eligibility, including
  # one self-serve trial per subscription, so a repeat start returns the trial that already exists.
  class StartTrialService
    include ::Gitlab::InternalEventsTracking

    STARTED_EVENT = 'artifact_registry_trial_started'
    FAILED_EVENT = 'artifact_registry_trial_start_failed'

    def initialize(organization:, current_user:)
      @organization = organization
      @current_user = current_user
      @trial = Trial.new(organization)
    end

    def execute
      return error(:forbidden) unless Ability.allowed?(current_user, :start_artifact_central_trial, organization)

      result = trial.start
      return start_failure(result) if result.error?

      started, status = result.payload.values_at(:started, :status)
      return failure(:ineligible, cdot_reason: started.refusal_reason) if started.refused?

      record_new_trial if started.success?

      return started_unread if started.success? && !status&.trial_active?
      return failure(:unavailable) if status.nil?
      return failure(status.trial_ended? ? :trial_ended : :unavailable) unless status.trial_active?

      ServiceResponse.success(payload: { status: status })
    end

    private

    attr_reader :organization, :current_user, :trial

    def record_new_trial
      track_internal_event(STARTED_EVENT, user: current_user, namespace: trial.billing_group)
      audit_instance_trial_start unless trial.saas?
    end

    def audit_instance_trial_start
      scope = ::Gitlab::Audit::InstanceScope.new

      ::Gitlab::Audit::Auditor.audit({
        name: 'artifact_registry_instance_trial_start',
        author: current_user,
        scope: scope,
        target: scope,
        message: 'Started the instance-wide Artifact Registry trial'
      })
    rescue StandardError => e
      # The trial already started in CustomersDot, so a failed audit write must not report a failed start.
      ::Gitlab::ErrorTracking.track_exception(e, organization_id: organization.id)
    end

    # @note CustomersDot created the trial but has not reported it yet, so the caller reads it again later.
    def started_unread
      ServiceResponse.success(payload: { status: nil })
    end

    # @note An anchor refusal tells the owner what to fix. An unidentified instance or a CustomersDot
    #   outage is just unavailable to them.
    def start_failure(result)
      return failure(:unavailable) if result.reason == :unavailable

      failure(result.reason, result.message)
    end

    # @note CustomersDot reasons are internal codes, so they go to the event and not to the user.
    def failure(reason, message = nil, cdot_reason: nil)
      track_internal_event(FAILED_EVENT, user: current_user, namespace: trial.billing_group,
        additional_properties: { label: reason.to_s, property: cdot_reason }.compact)

      error(reason, message)
    end

    def error(reason, message = nil)
      ServiceResponse.error(message: message.presence || error_message(reason), reason: reason)
    end

    def error_message(reason)
      {
        forbidden: s_('ArtifactRegistry|You do not have permission to start the Artifact Registry trial.'),
        ineligible: s_('ArtifactRegistry|This subscription cannot start an Artifact Registry trial. ' \
          'Contact sales to buy Artifact Registry.'),
        trial_ended: s_('ArtifactRegistry|The Artifact Registry trial has ended. ' \
          'Contact sales to keep using Artifact Registry.'),
        unavailable: s_('ArtifactRegistry|The Artifact Registry trial is not available right now. Try again later.')
      }.fetch(reason)
    end
  end
end
