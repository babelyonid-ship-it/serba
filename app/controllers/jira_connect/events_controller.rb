# frozen_string_literal: true

class JiraConnect::EventsController < JiraConnect::ApplicationController
  # See https://developer.atlassian.com/cloud/jira/software/app-descriptor/#lifecycle

  skip_before_action :verify_atlassian_jwt!
  before_action :verify_asymmetric_atlassian_jwt!

  def installed
    if jira_connect_domain_not_allowed?
      log_lifecycle_failure(action: :installed, errors: ['Jira domain is not allowlisted'])
      return head :unprocessable_entity
    end

    success = target_installation ? update_installation(target_installation) : create_installation

    if success
      head :ok
    else
      head :unprocessable_entity
    end
  end

  def uninstalled
    # The Forge preUninstall hook may have destroyed the row first.
    unless current_jira_installation
      log_lifecycle_failure(action: :uninstall, errors: ['Installation not found'])
      return head :ok
    end

    if JiraConnectInstallations::DestroyService.execute(
      current_jira_installation,
      jira_connect_base_path,
      jira_connect_events_uninstalled_path
    )
      head :ok
    else
      log_lifecycle_failure(action: :uninstall, errors: current_jira_installation&.errors&.full_messages)
      head :unprocessable_entity
    end
  end

  private

  def create_installation
    installation = save_new_installation(create_params)
    return true if installation.persisted?

    log_lifecycle_failure(action: :create, errors: installation.errors.full_messages)
    false
  end

  # @note The retry builds a new record: the claim metadata of the first one keeps its rolled-back id.
  def save_new_installation(attributes)
    JiraConnectInstallation.new(attributes).tap(&:save)
  rescue Cells::TransactionRecord::Error => e
    raise unless attributes.key?(:forge_installation_xid)

    save_new_installation(attributes.except(:forge_installation_xid)).tap { track_forge_installation_id_failure(e) }
  end

  def target_installation
    current_jira_installation || native_installation
  end
  strong_memoize_attr :target_installation

  def native_installation
    JiraConnectInstallation.find_native_by_cloud_id(
      cloud_id: transformed_params[:cloud_id], organization_id: Current.organization.id
    )
  end

  def update_installation(installation)
    # An adopted native row has no client key yet.
    attributes = installation.client_key? ? update_params : create_params
    response = execute_update(installation, attributes)
    return true if response.success?

    log_lifecycle_failure(action: :update, errors: extract_errors(response.message))
    false
  end

  # @note The retry loads the row again: after the failed commit the first record has no changes left to save.
  def execute_update(installation, attributes)
    JiraConnectInstallations::UpdateService.execute(installation, nil, attributes, skip_jira_admin_check: true)
  rescue Cells::TransactionRecord::Error => e
    raise unless attributes.key?(:forge_installation_xid)

    execute_update(JiraConnectInstallation.find(installation.id), attributes.except(:forge_installation_xid))
      .tap { track_forge_installation_id_failure(e) }
  end

  # @note A failed Topology Service claim of the Forge installation id must not fail the install,
  #   so the caller saves the row again without the id. A failure that this retry does not fix
  #   is not a Forge id failure, so the caller tracks it only after the retry.
  def track_forge_installation_id_failure(error)
    Gitlab::ErrorTracking.track_exception(error, jira_client_key: transformed_params[:client_key])
  end

  def extract_errors(message)
    return message.full_messages if message.respond_to?(:full_messages)

    Array.wrap(message)
  end

  def log_lifecycle_failure(action:, errors:)
    Gitlab::IntegrationsLogger.info(
      integration: 'JiraConnect',
      message: 'JiraConnect lifecycle event rejected',
      jira_event_action: action,
      jira_client_key: transformed_params[:client_key],
      jira_errors: errors
    )
  end

  def jira_connect_domain_not_allowed?
    allowlist = Gitlab::CurrentSettings.jira_connect_domain_allowlist
    return false if allowlist.empty?

    allowlist.exclude?(jira_connect_base_url_host)
  end

  def jira_connect_base_url_host
    base_url = transformed_params[:base_url]
    return '' if base_url.blank?

    URI(base_url).host.to_s.downcase
  rescue URI::InvalidURIError
    ''
  end

  def create_params
    transformed_params
      .permit(:client_key, :shared_secret, :base_url, :display_url, :cloud_id)
      .merge(organization_id: Current.organization.id)
      .merge(forge_installation_params)
  end

  def update_params
    transformed_params
      .permit(:shared_secret, :base_url, :display_url, :cloud_id)
      .merge(organization_id: Current.organization.id)
      .merge(forge_installation_params)
  end

  # @note A value that is not an installation ARI, or that another installation holds, is ignored,
  #   so it cannot make the install fail. An event without a client key gets no id, because the id
  #   turns off the Connect validations of the row. The unsigned event never replaces an id that
  #   the row holds.
  # @todo Let the register call replace a stale id: https://gitlab.com/gitlab-org/gitlab/-/work_items/646888
  def forge_installation_params
    return {} unless Feature.enabled?(:jira_connect_accept_forge_invocation_tokens, Feature.current_request)
    return {} if transformed_params[:client_key].blank?

    forge_installation_xid = transformed_params[:installation_id].to_s
    return {} if forge_installation_xid.blank?
    return {} unless forge_installation_xid_ari?(forge_installation_xid)
    return {} if forge_installation_xid_kept?(forge_installation_xid)
    return {} if forge_installation_xid_held_elsewhere?(forge_installation_xid)

    { forge_installation_xid: forge_installation_xid }
  end

  def forge_installation_xid_ari?(forge_installation_xid)
    return true if forge_installation_xid.match?(JiraConnectInstallation::FORGE_INSTALLATION_XID_REGEX)

    log_skipped_forge_installation_xid('JiraConnect skipped a Forge installation id that is not an installation ARI')
    false
  end

  def forge_installation_xid_kept?(forge_installation_xid)
    held_xid = target_installation&.forge_installation_xid
    return false if held_xid.blank?

    unless held_xid == forge_installation_xid
      log_skipped_forge_installation_xid('JiraConnect kept the Forge installation id of the installation')
    end

    true
  end

  def forge_installation_xid_held_elsewhere?(forge_installation_xid)
    return false unless JiraConnectInstallation.forge_installation_xid_held?(forge_installation_xid,
      except: target_installation)

    log_skipped_forge_installation_xid('JiraConnect skipped the Forge installation id held by another installation')
    true
  end

  def log_skipped_forge_installation_xid(message)
    Gitlab::IntegrationsLogger.info(
      integration: 'JiraConnect', message: message, jira_client_key: transformed_params[:client_key]
    )
  end

  def transformed_params
    @transformed_params ||= params
      .permit(:clientKey, :sharedSecret, :baseUrl, :displayUrl, :cloudId, :installationId)
      .transform_keys(&:underscore)
  end

  def verify_asymmetric_atlassian_jwt!
    token = auth_token
    return head :unauthorized unless valid_token_size?(token)

    asymmetric_jwt = Atlassian::JiraConnect::Jwt::Asymmetric.new(
      token,
      jwt_verification_claims,
      base_url: transformed_params[:base_url]
    )
    return head :unauthorized unless asymmetric_jwt.valid?

    @current_jira_installation = JiraConnectInstallation.find_by_client_key_and_organization_id(
      asymmetric_jwt.iss_claim,
      Current.organization.id
    )
  end

  def jwt_verification_claims
    {
      aud: calculate_audiences,
      iss: transformed_params[:client_key],
      qsh: Atlassian::Jwt.create_query_string_hash(request.url, request.method, jira_connect_base_url)
    }
  end

  def calculate_audiences
    audiences = if Gitlab.config.jira_connect.enforce_jira_base_url_https
                  [jira_connect_base_url(protocol: 'https')]
                else
                  [jira_connect_base_url]
                end

    if (additional_url = Gitlab::CurrentSettings.jira_connect_additional_audience_url).present?
      audiences << Gitlab::Utils.append_path(additional_url, "-/jira_connect")
    end

    audiences
  end
end
