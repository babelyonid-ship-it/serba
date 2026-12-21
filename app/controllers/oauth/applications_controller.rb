# frozen_string_literal: true

class Oauth::ApplicationsController < Doorkeeper::ApplicationsController
  include Gitlab::GonHelper
  include PageLayoutHelper
  include OauthApplications
  include InitializesCurrentUserMode
  include CurrentOrganization

  # Defined by the `Doorkeeper::ApplicationsController` and is redundant as we call `authenticate_user!` below. Not
  # defining or skipping this will result in a `403` response to all requests.
  skip_before_action :authenticate_admin!

  prepend_before_action :verify_user_oauth_applications_enabled, except: :index
  prepend_before_action :authenticate_user!
  before_action :add_gon_variables
  before_action :load_scopes, only: [:index, :create, :edit, :update]
  before_action :set_current_organization
  before_action :enforce_organization_maintenance_mode

  around_action :set_locale

  layout 'profile'

  def index
    set_index_vars
  end

  def show
    prepare_granular_scopes_row
  end

  def create
    @application = Applications::CreateService
      .new(current_user, request, application_params_with_granular_scopes)
      .execute

    if @application.persisted?
      flash[:notice] = I18n.t(:notice, scope: [:doorkeeper, :flash, :applications, :create])

      @created = true
      prepare_granular_scopes_row
      render :show
    else
      set_index_vars
      render :index
    end
  end

  def update
    result = Authn::OauthApplications::UpdateService.new(
      @application, current_user: current_user, params: application_update_params_with_granular_scopes
    ).execute

    if result.success?
      redirect_to oauth_application_url(@application),
        notice: I18n.t(:notice, scope: [:doorkeeper, :flash, :applications, :update])
    else
      render :edit
    end
  end

  def renew
    set_application

    @application.renew_secret

    if @application.save
      render json: { secret: @application.plaintext_secret }
    else
      render json: { errors: @application.errors }, status: :unprocessable_entity
    end
  end

  private

  def prepare_granular_scopes_row
    @show_granular_scopes_row = Feature.enabled?(:granular_oauth_tokens, current_user)
    @application.preload_granular_scopes if @show_granular_scopes_row
  end

  def verify_user_oauth_applications_enabled
    return if Gitlab::CurrentSettings.user_oauth_applications?

    redirect_to user_settings_profile_path
  end

  def set_index_vars
    @applications = current_user.oauth_applications.keyset_paginate(cursor: params.permit(:cursor)[:cursor])
    @applications_total_count = current_user.oauth_applications.count
    @authorized_records = paginate_authorized_records(authorized_records)
    @granted_scopes = granted_scopes_for(@authorized_records)

    # Don't overwrite a value possibly set by `create`
    @application ||= Authn::OauthApplication.new
  end

  def authorized_records
    tokens = current_user.oauth_authorized_tokens.latest_per_application.preload_application
    return tokens.to_a unless Feature.enabled?(:iam_svc_oauth, current_user)

    consents = with_remote_applications(
      current_user.oauth_consents.authorized.latest_per_application.preload_application.to_a
    )

    # During gradual rollout a user may have both pre-FF Doorkeeper tokens
    # and post-FF consents for the same application. Show both lists,
    # deduped by client_id with consent winning, ordered by recency.
    consent_client_ids = consents.map(&:client_id).to_set
    deduped_tokens = tokens.reject { |token| consent_client_ids.include?(token.application&.uid) }
    (consents + deduped_tokens).sort_by { |record| -record.created_at.to_i }
  end

  def paginate_authorized_records(records)
    paginated = Kaminari.paginate_array(records).page(1)
    last_page = [paginated.total_pages, 1].max

    paginated.page(params.permit(:authorized_page)[:authorized_page].to_i.clamp(1, last_page))
  end

  # @note The grant holds what the user agreed to, which can differ from the set the application declares now
  def granted_scopes_for(records)
    return {} unless Feature.enabled?(:granular_oauth_tokens, current_user)

    application_ids = records.filter_map { |record| record.application&.id if granular_record?(record) }
    return {} if application_ids.empty?

    grants = current_user.oauth_consent_grants.active.for_application(application_ids).load_with_granular_scopes
    helpers.visible_granted_scopes(current_user, grants)
  end

  def granular_record?(record)
    scopes = record.respond_to?(:granted_scopes) ? record.granted_scopes : record.scopes.to_a
    scopes.include?(::Gitlab::Auth::GRANULAR_SCOPE.to_s)
  end

  # A consent whose application lives on another cell has no local row, so IAM
  # describes it. Consents IAM no longer knows about are left out.
  def with_remote_applications(consents)
    lookup = Authn::IamService::OauthApplicationLookup.new

    consents.select do |consent|
      next true if consent.application

      consent.remote_application = lookup.find(consent.client_id)
      !consent.remote_application.nil?
    end
  end

  # Override Doorkeeper to scope to the current user
  def set_application
    @application = current_user.oauth_applications.find(params.permit(:id)[:id])
  end

  rescue_from ActiveRecord::RecordNotFound do |_exception|
    render "errors/not_found", layout: "errors", status: :not_found
  end

  def application_params
    super.tap do |params|
      params[:owner] = current_user
      params[:organization] = Current.organization
    end
  end

  def set_locale(&block)
    Gitlab::I18n.with_user_locale(current_user, &block)
  end

  def organization_params
    params.permit(
      :controller, :namespace_id, :group_id, :id, :organization_path
    )
  end
end
