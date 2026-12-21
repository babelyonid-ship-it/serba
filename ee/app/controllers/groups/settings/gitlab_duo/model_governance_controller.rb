# frozen_string_literal: true

module Groups
  module Settings
    module GitlabDuo
      class ModelGovernanceController < Groups::ApplicationController
        feature_category :ai_abstraction_layer

        before_action :check_feature_access!

        def index; end

        private

        def check_feature_access!
          render_404 unless ::Ai::ModelBoundary::LevelAccess.top_level_page?(current_user, group)
        end
      end
    end
  end
end
