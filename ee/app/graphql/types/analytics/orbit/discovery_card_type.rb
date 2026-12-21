# frozen_string_literal: true

module Types
  module Analytics
    module Orbit
      class DiscoveryCardType < BaseObject # rubocop:disable Graphql/AuthorizeTypes -- parent field authorizes
        graphql_name 'OrbitDiscoveryCard'
        feature_category :knowledge_graph
        description 'Card that offers GitLab Orbit to an Owner of a top-level group, as part of the ' \
          '`orbit_discovery_card` experiment.'

        authorize_granular_token parent_authorizes: :read_orbit_setting

        # The experiment step is here, not on the parent field, so that it runs only when a field is selected.
        field :show, GraphQL::Types::Boolean,
          null: true,
          method: :show?,
          description: 'Indicates whether the card is shown to the current user. When the card can be offered, ' \
            'resolving this field enters the top-level group into the experiment and records a `render` event ' \
            'for the page. False when the `orbit_discovery_card` experiment or the feature flag for the page ' \
            'is disabled.',
          experiment: { milestone: '19.8' }

        field :experiment_context, DiscoveryCardExperimentContextType,
          null: true,
          description: 'Experiment context for the events of the card. Null when the card is not shown. ' \
            'Resolving this field has the same effect as `show`.',
          experiment: { milestone: '19.8' }
      end
    end
  end
end
