# frozen_string_literal: true

module Groups
  module Settings
    class OrbitController < Groups::ApplicationController
      before_action :authorize_orbit_settings!
      before_action :track_orbit_page_opened

      feature_category :knowledge_graph
      urgency :low

      private

      def authorize_orbit_settings!
        render_404 unless can?(current_user, :read_orbit_setting, group)
      end

      def track_orbit_page_opened
        ::Analytics::Orbit::DiscoveryCard.track_settings_opened(group, current_user)
      end
    end
  end
end
