# frozen_string_literal: true

module Types
  module Analytics
    module Orbit
      class DiscoveryCardExperimentContextType < BaseObject # rubocop:disable Graphql/AuthorizeTypes -- parent field authorizes
        graphql_name 'OrbitDiscoveryCardExperimentContext'
        feature_category :knowledge_graph
        description 'Experiment context that the events of the Orbit discovery card are tracked with.'

        authorize_granular_token parent_authorizes: :read_orbit_setting

        field :experiment, GraphQL::Types::String,
          null: false,
          description: 'Name of the experiment.',
          experiment: { milestone: '19.8' }

        field :key, GraphQL::Types::String,
          null: false,
          description: 'Key of the top-level group in the experiment.',
          experiment: { milestone: '19.8' }

        field :variant, GraphQL::Types::String,
          null: false,
          description: 'Variant of the experiment that the top-level group is assigned to.',
          experiment: { milestone: '19.8' }
      end
    end
  end
end
