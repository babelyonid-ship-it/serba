# frozen_string_literal: true

class Projects::ForksController < Projects::ApplicationController
  include ContinueParams
  include RendersMemberAccess
  include RendersProjectsList
  include Gitlab::Utils::StrongMemoize

  # Authorize
  before_action :disable_query_limiting, only: [:create]
  before_action :require_non_empty_project
  before_action :authorize_read_code!
  before_action :authenticate_user!, only: [:new, :create]
  before_action :authorize_fork_project!, except: [:index]
  before_action :authorize_fork_namespace!, only: [:create]

  feature_category :source_code_management
  urgency :low, [:index]

  def index
    @sort = forks_params[:sort]

    @forks = load_forks.page(forks_params[:page])

    prepare_projects_for_rendering(@forks)

    respond_to do |format|
      format.html { assign_forks_counts }

      format.json do
        render json: {
          html: view_to_html_string("projects/forks/_projects", projects: @forks)
        }
      end
    end
  end

  def new
    respond_to do |format|
      format.html do
        @own_namespace = current_user.namespace if can_fork_to?(current_user.namespace)
        @project = project
      end

      format.json do
        namespaces = load_namespaces_with_associations - [project.namespace]

        namespaces = [current_user.namespace] + namespaces if can_fork_to?(current_user.namespace)

        render json: {
          namespaces: ForkNamespaceSerializer.new.represent(
            namespaces,
            project: project,
            current_user: current_user,
            memberships: memberships_hash,
            forked_projects: forked_projects_by_namespace(namespaces)
          )
        }
      end
    end
  end

  def create
    @forked_project = existing_fork

    unless @forked_project
      @fork_response = path_taken_response || fork_service.execute

      @forked_project ||= @fork_response[:project] if @fork_response.success?
    end

    if defined?(@fork_response) && @fork_response.error?
      render :error
    elsif @forked_project.import_in_progress?
      redirect_to project_import_path(@forked_project, continue: fork_continue_params)
    elsif continue_params[:to]
      redirect_to continue_params[:to], notice: fork_continue_params[:notice]
    else
      redirect_to project_path(@forked_project),
        notice: "The project '#{@forked_project.name}' was successfully forked."
    end
  end

  private

  def assign_forks_counts
    counts = project.forks.group(:visibility_level).count # rubocop: disable CodeReuse/ActiveRecord -- single-use grouped count

    @total_forks_count    = counts.values.sum
    @public_forks_count   = counts.fetch(Gitlab::VisibilityLevel::PUBLIC, 0)
    @internal_forks_count = counts.fetch(Gitlab::VisibilityLevel::INTERNAL, 0)
    @private_forks_count  = @total_forks_count - @public_forks_count - @internal_forks_count
  end

  # @note Edit flows pass `continue` and no path, so any fork in the namespace will do, as in CreatesCommit.
  def existing_fork
    return fork_namespace.find_fork_of(project) if continue_params[:to]

    fork = fork_namespace.projects.find_by(path: project.path) # rubocop: disable CodeReuse/ActiveRecord -- single-use lookup
    fork if fork&.forked_from_project == project
  end

  def path_taken_response
    return unless continue_params[:to]

    taken = fork_namespace.projects.iwhere(path: project.path).first
    return unless taken

    ServiceResponse.error(
      message: format(
        _("You already have a project at %{path}, so a fork can't be created there. " \
          "Choose a different project slug."),
        path: taken.full_path
      )
    )
  end

  def fork_continue_params
    return continue_params unless @fork_response.nil?

    continue_params.merge({
      notice: continue_params[:notice]&.sub(helpers.edit_in_new_fork_notice, helpers.edit_in_existing_fork_notice),
      notice_now: continue_params[:notice_now]&.sub(
        helpers.edit_in_new_fork_notice_now, helpers.edit_in_existing_fork_notice_now
      )
    }.compact)
  end

  def can_fork_to?(_namespace)
    ForkTargetsFinder.new(@project, current_user).execute.id_in(current_user.namespace).any?
  end

  def load_forks
    forks = ForkProjectsFinder.new(
      project,
      params: forks_params.merge(search: forks_params[:filter_projects]),
      current_user: current_user
    ).execute

    # rubocop: disable CodeReuse/ActiveRecord
    forks.includes(:route, :creator, :group, :topics, :project_feature, namespace: [:route, :owner])
    # rubocop: enable CodeReuse/ActiveRecord
  end

  def fork_service
    ::Projects::ForkService.new(project, current_user, fork_params)
  end
  strong_memoize_attr :fork_service

  def fork_namespace
    Namespace.find(namespace_key_param) if namespace_key_param.present?
  end
  strong_memoize_attr :fork_namespace

  def namespace_key_param
    params.permit(:namespace_key)[:namespace_key]
  end

  def forks_params
    params.permit(:filter_projects, :sort, :page)
  end

  def fork_params
    params.permit(:path, :name, :description, :visibility).tap do |param|
      param[:namespace] = fork_namespace
    end
  end

  def authorize_fork_namespace!
    access_denied! unless fork_namespace && fork_service.valid_fork_target?
  end

  def disable_query_limiting
    Gitlab::QueryLimiting.disable!('https://gitlab.com/gitlab-org/gitlab/-/issues/20783')
  end

  def load_namespaces_with_associations
    @load_namespaces_with_associations ||= fork_service
      .valid_fork_targets(only_groups: true)
      .with_deletion_schedule_only
      .with_route
      .with_namespace_details
  end

  def memberships_hash
    # rubocop: disable CodeReuse/ActiveRecord
    current_user.members.where(source: load_namespaces_with_associations).index_by(&:source_id)
    # rubocop: enable CodeReuse/ActiveRecord
  end

  def forked_projects_by_namespace(namespaces)
    # rubocop: disable CodeReuse/ActiveRecord
    project.forks.where(namespace: namespaces).includes(:namespace).index_by(&:namespace_id)
    # rubocop: enable CodeReuse/ActiveRecord
  end
end

Projects::ForksController.prepend_mod_with('Projects::ForksController')
