# frozen_string_literal: true

class DashboardEnvironmentsProjectEntity < Grape::Entity
  include RequestAwareEntity

  expose :id
  expose :name
  expose :avatar_url
  expose :web_url
  expose :web_path do |project|
    project_path(project)
  end

  expose :remove_path do |project|
    remove_operations_environments_project_path(project_id: project.id)
  end

  expose :namespace, using: API::Entities::NamespaceBasic
  expose :environments_for_dashboard, as: :environments, using: DashboardEnvironmentEntity do |project|
    if Ability.allowed?(current_user, :read_environment, project)
      project.environments_for_dashboard
    else
      []
    end
  end

  private

  def current_user
    request.current_user
  end
end
