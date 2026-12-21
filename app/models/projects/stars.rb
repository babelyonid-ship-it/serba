# frozen_string_literal: true

module Projects
  class Stars
    def initialize(user)
      @user = user
    end

    def starred?(project)
      user.starred_projects.exists?(project.id)
    end

    private

    attr_reader :user
  end
end
