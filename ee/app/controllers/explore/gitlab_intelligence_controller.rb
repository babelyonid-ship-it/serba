# frozen_string_literal: true

module Explore
  class GitlabIntelligenceController < Explore::ApplicationController
    feature_category :custom_dashboards_foundation
    before_action :authenticate_user!
    before_action :authorize_read_gitlab_intelligence!
    # Every flag the app reads, as `FEATURE_FLAGS` in
    # `ee/app/assets/javascripts/explore/gitlab_intelligence/feature_flags.js` declares them.
    before_action do
      push_frontend_feature_flag(:analytics_dashboard_themes, current_user)
    end

    def index; end

    private

    def authorize_read_gitlab_intelligence!
      render_404 unless can?(current_user, :read_gitlab_intelligence)
    end
  end
end
