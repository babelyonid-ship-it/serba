# frozen_string_literal: true

# Points the engine behind Gitlab::Glaz.govern_policy_engine at the Policy Platform, so an
# evaluation without policies handed over fetches them there. Without the platform, or with an
# address or store client GLAZ refuses, the engine has no store and such an evaluation fails closed.
Rails.application.config.to_prepare do
  endpoint = (Govern::PolicyPlatform.endpoint if Govern::PolicyPlatform.enabled?)

  begin
    Gitlab::Glaz::GovernPolicyEngine.policy_platform_endpoint = endpoint
    # The gem keeps no failed build, so a store client that cannot start would fail every evaluation.
    Gitlab::Glaz.govern_policy_engine
  rescue ArgumentError, RuntimeError => e
    # The gem's messages never echo the endpoint, which could carry credentials.
    Gitlab::AppLogger.error(
      message: 'GLAZ policy engine cannot use the Policy Platform, so it has no store',
      Labkit::Fields::ERROR_TYPE => e.class.name,
      Labkit::Fields::ERROR_MESSAGE => e.message
    )
    Gitlab::Glaz::GovernPolicyEngine.policy_platform_endpoint = nil
  end
end
