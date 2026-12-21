# frozen_string_literal: true

class JiraConnect::ApplicationController < ApplicationController
  include Gitlab::Utils::StrongMemoize

  skip_before_action :authenticate_user!
  skip_before_action :verify_authenticity_token
  before_action :verify_atlassian_jwt!

  feature_category :team_planning

  attr_reader :current_jira_installation

  # Actions the Forge app calls with a Forge Invocation Token. Every other
  # action accepts a Connect JWT only.
  class_attribute :forge_invocation_token_actions, instance_accessor: false, default: []

  def self.accept_forge_invocation_token(*actions)
    self.forge_invocation_token_actions = actions.map(&:to_s)
  end

  # Actions the page opened from the Forge admin page calls with a GitLab-minted
  # token. Every other action refuses it.
  class_attribute :gitlab_minted_jwt_actions, instance_accessor: false, default: []

  def self.accept_gitlab_minted_jwt(*actions)
    self.gitlab_minted_jwt_actions = actions.map(&:to_s)
  end

  private

  def verify_atlassian_jwt!
    return verify_forge_invocation_token! if forge_invocation_token

    return render_403 unless atlassian_jwt_valid?
    return render_403 unless gitlab_minted_jwt_allowed?

    @current_jira_installation = installation_from_jwt
  end

  # @note The minted page token only opens the page. The page calls the API with
  #   its minted context token. With the flag off, no minted token is accepted.
  def gitlab_minted_jwt_allowed?
    return true unless jwt.gitlab_minted?
    return false unless self.class.gitlab_minted_jwt_actions.include?(action_name)
    return false unless Feature.enabled?(:jira_connect_accept_forge_invocation_tokens, Feature.current_request)

    jwt.verify_context_qsh_claim || jwt.verify_qsh_claim(request.url, request.method, jira_connect_base_url)
  end

  def verify_forge_invocation_token!
    @current_jira_installation = installation_from_forge_token

    render_403 unless current_jira_installation
  end

  def verify_qsh_claim!
    return verify_forge_request_format! if forge_invocation_token

    # JWT exists here because verify_atlassian_jwt! runs before this method
    return if request.format.json? && jwt.verify_context_qsh_claim

    # Make sure `qsh` claim matches the current request
    render_403 unless jwt.verify_qsh_claim(request.url, request.method, jira_connect_base_url)
  end

  def atlassian_jwt_valid?
    return false unless installation_from_jwt

    # Verify JWT signature with our stored `shared_secret`
    # JWT is expected to exist since installation lookup succeeded
    jwt.valid?(installation_from_jwt.shared_secret)
  end

  def installation_from_jwt
    return unless jwt
    return unless jwt.iss_claim

    JiraConnectInstallation.find_by_client_key_and_organization_id(jwt.iss_claim, Current.organization.id)
  end
  strong_memoize_attr :installation_from_jwt

  def installation_from_forge_token
    JiraConnectInstallation.find_or_backfill_by_forge_token(
      installation_id: forge_invocation_token.installation_id,
      cloud_id: forge_invocation_token.cloud_id,
      organization_id: Current.organization.id
    )
  end

  # @note The Forge app reads JSON only. The HTML page needs a Connect JWT bound to its URL.
  def verify_forge_request_format!
    render_403 unless request.format.json?
  end

  # @note Jira sends Connect JWTs with the JWT scheme, Forge sends the FIT as a bearer.
  def forge_invocation_token
    return unless self.class.forge_invocation_token_actions.include?(action_name)
    return unless Feature.enabled?(:jira_connect_accept_forge_invocation_tokens, Feature.current_request)

    scheme, token = request.headers['Authorization'].to_s.split(' ', 2)

    return unless scheme == 'Bearer'

    Atlassian::Forge::InvocationToken.verified(
      token, require_audience: true, exp_leeway: forge_invocation_token_exp_leeway
    )
  end
  strong_memoize_attr :forge_invocation_token

  # @note The leeway has its own flag so the FIT rollout does not wait for AppSec to agree on it.
  def forge_invocation_token_exp_leeway
    return 0 unless Feature.enabled?(:jira_connect_forge_fit_exp_leeway, Feature.current_request)

    Atlassian::Forge::InvocationToken::EXP_LEEWAY_SECONDS
  end

  def jira_user
    return unless installation_from_jwt
    # JWT exists here since installation_from_jwt succeeded with jwt.iss_claim
    return unless jwt.sub_claim

    # This only works for Jira Cloud installations.
    installation_from_jwt.client.user_info(jwt.sub_claim)
  end
  strong_memoize_attr :jira_user

  def jwt
    token = auth_token
    return unless valid_token_size?(token)

    Atlassian::JiraConnect::Jwt::Symmetric.new(token)
  end
  strong_memoize_attr :jwt

  def valid_token_size?(token)
    Atlassian::JiraConnect::JwtValidator.valid_token_size?(token)
  end

  def auth_token
    params.permit(:jwt)[:jwt] || request.headers['Authorization']&.split(' ', 2)&.last
  end
end

JiraConnect::ApplicationController.prepend_mod
