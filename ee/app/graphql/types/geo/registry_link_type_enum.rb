# frozen_string_literal: true

module Types
  module Geo
    class RegistryLinkTypeEnum < BaseEnum
      graphql_name 'GeoRegistryLinkType'
      description 'Type of a link related to the model record of a Geo registry'

      DESCRIPTIONS = {
        ::Gitlab::Geo::ModelLinks::VIEW_MODEL => 'Page of the resource that owns the record.',
        ::Gitlab::Geo::ModelLinks::MODEL_DOCS => "Documentation of the record's feature.",
        ::Gitlab::Geo::ModelLinks::TROUBLESHOOTING => 'Geo troubleshooting documentation.'
      }.freeze

      ::Gitlab::Geo::ModelLinks::TYPES.each do |type|
        value type.upcase, value: type, description: DESCRIPTIONS.fetch(type)
      end
    end
  end
end
