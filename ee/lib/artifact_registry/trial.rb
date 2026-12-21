# frozen_string_literal: true

module ArtifactRegistry
  # The Artifact Registry product trial, as CustomersDot reports it. GitLab.com keys the trial by the billing
  # anchor group. GitLab Self-Managed and GitLab Dedicated key it by the instance, whatever its top-level groups.
  class Trial
    include ::Gitlab::Utils::StrongMemoize

    TRIAL_TYPE = :artifact_registry

    # Status reads run on page loads, so a stalled CustomersDot must not stall the page.
    STATUS_HTTP_TIMEOUT_SECONDS = 2.0

    def initialize(organization)
      @organization = organization
    end

    def status
      identity = cdot_identity
      return identity if identity.is_a?(ServiceResponse)

      status = client.product_trial(
        trial_type: TRIAL_TYPE, timeout: STATUS_HTTP_TIMEOUT_SECONDS, **identity
      )

      ServiceResponse.success(payload: { status: status })
    rescue ::Gitlab::SubscriptionPortal::ProductTrialResponse::UnavailableError => e
      # An unreachable CustomersDot fails every page load, so log a warning instead of reporting it.
      log_unavailable(e)

      unavailable
    rescue ::Gitlab::SubscriptionPortal::ProductTrialResponse::Error => e
      ::Gitlab::ErrorTracking.track_exception(e, organization_id: organization.id)

      unavailable
    end

    def start
      identity = cdot_identity
      return identity if identity.is_a?(ServiceResponse)

      started = client.start_product_trial(trial_type: TRIAL_TYPE, **identity)
      return ServiceResponse.success(payload: { started: started, status: nil }) if started.refused?

      ServiceResponse.success(payload: { started: started, status: read_after_start(started, identity) })
    rescue ::Gitlab::SubscriptionPortal::StartProductTrialResponse::Error => e
      ::Gitlab::ErrorTracking.track_exception(e, organization_id: organization.id)

      unavailable
    end

    def billing_group
      billing_anchor.payload[:group] if saas?
    end

    def saas?
      ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
    end

    private

    attr_reader :organization

    def log_unavailable(error)
      logger.warn(
        Labkit::Fields::CLASS_NAME => self.class.name,
        Labkit::Fields::LOG_MESSAGE => 'CustomersDot unavailable',
        Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
        Labkit::Fields::HTTP_STATUS_CODE => error.cdot_status,
        Labkit::Fields::ERROR_TYPE => error.class.name,
        Labkit::Fields::ERROR_MESSAGE => error.message
      )
    end

    def logger
      Logger.build
    end

    def client
      ::Gitlab::SubscriptionPortal::Client
    end

    def unavailable
      ServiceResponse.error(message: 'CustomersDot request failed', reason: :unavailable)
    end

    # @note 201 and 409 both mean a trial exists. Only a live read says whether it is active.
    def read_after_start(started, identity)
      client.expire_product_trial_cache(trial_type: TRIAL_TYPE, **identity)
      status = client.product_trial(trial_type: TRIAL_TYPE, **identity)
      # CustomersDot may not report a new trial yet, so the caller's next read must not get this cached answer.
      client.expire_product_trial_cache(trial_type: TRIAL_TYPE, **identity) if started.success? && !status.trial_active?
      status
    rescue ::Gitlab::SubscriptionPortal::ProductTrialResponse::Error => e
      ::Gitlab::ErrorTracking.track_exception(e, organization_id: organization.id)
      nil
    end

    def cdot_identity
      return instance_identity unless saas?

      anchor = billing_anchor
      return anchor if anchor.error?

      { namespace_id: anchor.payload[:group].id }
    end

    def billing_anchor
      BillingAnchor.resolve(organization)
    end
    strong_memoize_attr :billing_anchor

    # @note CustomersDot recognizes an instance only through its online cloud license, and the client
    #   raises RuntimeError without a license. A blank UUID would make it raise ArgumentError.
    def instance_identity
      unless ::License.current&.online_cloud_license?
        return ServiceResponse.error(message: 'Instance has no online cloud license', reason: :unavailable)
      end

      uuid = ::Gitlab::CurrentSettings.uuid
      return { instance_id: uuid } if uuid.present?

      ServiceResponse.error(message: 'Instance has no UUID to identify it to CustomersDot', reason: :unavailable)
    end
  end
end
