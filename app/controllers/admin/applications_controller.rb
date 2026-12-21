# frozen_string_literal: true

class Admin::ApplicationsController < Admin::ApplicationController
  include OauthApplications

  before_action :set_application, only: [:show, :edit, :update, :renew, :destroy]
  before_action :load_scopes, only: [:new, :create, :edit, :update]

  feature_category :system_access

  def index
    applications = ApplicationsFinder.new.execute
    @applications = applications.keyset_paginate(cursor: pagination_params[:cursor])
    @applications_total_count = applications.count
  end

  def show
    @application.preload_granular_scopes if Feature.enabled?(:granular_oauth_tokens, current_user)
  end

  def new
    @application = Authn::OauthApplication.new
  end

  def edit; end

  def create
    service = Applications::CreateService.new(current_user, request, application_params_with_granular_scopes)
    @application = service.execute

    if @application.persisted?
      flash[:notice] = I18n.t(:notice, scope: [:doorkeeper, :flash, :applications, :create])
      warning = granular_scopes_warning(service.declaration)
      flash.now[:warning] = warning if warning

      @created = true
      @application.preload_granular_scopes if Feature.enabled?(:granular_oauth_tokens, current_user)
      render :show
    else
      render :new
    end
  end

  def update
    if update_application
      redirect_to admin_application_path(@application), notice: _('Application was successfully updated.'),
        flash: { warning: @granular_scopes_warning }.compact
    else
      render :edit
    end
  end

  def renew
    @application.renew_secret

    if @application.save
      render json: { secret: @application.plaintext_secret }
    else
      render json: { errors: @application.errors }, status: :unprocessable_entity
    end
  end

  def destroy
    @application.destroy
    redirect_to admin_applications_url, status: :found, notice: _('Application was successfully destroyed.')
  end

  def reset_web_ide_oauth_application_settings
    success = ::WebIde::DefaultOauthApplication.reset_oauth_application_settings

    return render json: {}, status: :internal_server_error unless success

    render json: {}
  end

  private

  def set_application
    @application = ApplicationsFinder.new(id: applications_finder_params[:id]).execute
  end

  def permitted_params
    super << :trusted
  end

  def application_params
    super.tap do |params|
      params[:owner] = nil
      params[:organization] = admin_current_organization
    end
  end

  def update_application
    # update_oauth_application does not cover a self-registered application, so it keeps the plain update
    if @application.self_registered?
      audit = Authn::OauthApplications::AuditUpdateService.new(@application, current_user: current_user)
      updated = @application.update(application_params)
      audit.execute if updated

      return updated
    end

    result = Authn::OauthApplications::UpdateService.new(
      @application, current_user: current_user, params: application_update_params_with_granular_scopes
    ).execute
    @granular_scopes_warning = granular_scopes_warning(result.payload[:declaration])

    result.success?
  end

  def granular_scopes_warning(declaration)
    declaration&.payload&.dig(:warnings).presence&.to_sentence
  end

  def pagination_params
    params.permit(:cursor)
  end

  def applications_finder_params
    params.permit(:id)
  end
end
