# frozen_string_literal: true

module Projects
  class ToggleStarService < ::BaseProjectService
    def execute
      unless current_user && Ability.allowed?(current_user, :read_project, project)
        return ServiceResponse.error(
          message: _('You are not allowed to star or unstar this project.'), reason: :forbidden
        )
      end

      UsersStarProject.transaction do
        user_star_project = current_user.users_star_projects
            .lock_for_user_and_project(current_user, project).first

        if user_star_project
          user_star_project.destroy
        else
          UsersStarProject.create!(project: project, user: current_user)
        end
      end

      ServiceResponse.success
    end
  end
end

Projects::ToggleStarService.prepend_mod
