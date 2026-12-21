# frozen_string_literal: true

module Types
  module Analytics
    module Orbit
      class DiscoveryCardPageEnum < BaseEnum
        graphql_name 'OrbitDiscoveryCardPage'
        description 'Pages that can show the Orbit discovery card.'

        value 'PROJECT_OVERVIEW',
          value: :project_overview,
          description: 'Overview page of a project. The card is shown on this page only when the ' \
            '`orbit_discovery_card_project_overview` feature flag is enabled.'
      end
    end
  end
end
