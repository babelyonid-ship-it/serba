# frozen_string_literal: true

class Projects::Quality::TestCasesController < Projects::ApplicationController
  prepend_before_action :authenticate_user!, only: [:new]

  before_action :check_quality_management_available!
  before_action :authorize_read_issue!
  before_action :authorize_create_test_case!, only: [:new]
  before_action only: [:index] do
    push_frontend_feature_flag(:work_item_test_case_migration, project.root_ancestor)
  end

  feature_category :quality_management
  urgency :low, [:index]
  urgency :default, [:new, :show]

  def index
    respond_to do |format|
      format.html
    end
  end

  def new
    if Feature.enabled?(:work_item_test_case_migration, project.root_ancestor)
      return redirect_to project_quality_test_cases_path(project)
    end

    respond_to do |format|
      format.html
    end
  end

  def show
    @test_case = test_cases_finder
                  .execute
                  .iid_in(id_param)
                  .without_order
                  .take! # rubocop: disable CodeReuse/ActiveRecord

    unless @test_case.require_legacy_views?
      return redirect_to Gitlab::UrlBuilder.build(@test_case, only_path: true, params: request.query_parameters)
    end

    serializer = IssueSerializer.new(current_user: current_user, project: project)

    @issuable_sidebar = serializer.represent(@test_case, serializer: 'sidebar')

    respond_to do |format|
      format.html
    end
  end

  private

  def id_param
    params.permit(:id)[:id]
  end

  def test_cases_finder
    IssuesFinder.new(current_user, project_id: project.id, issue_types: :test_case)
  end
end
