# frozen_string_literal: true

module Types
  module Geo
    # rubocop:disable Graphql/AuthorizeTypes -- because it is included
    class UploadRegistryType < BaseObject
      graphql_name 'UploadRegistry'
      description 'Represents the Geo replication and verification state of an upload.'

      include ::Types::Geo::RegistryType

      field :file_id, GraphQL::Types::ID, null: false, description: 'ID of the Upload.'

      private

      # @note Rows from Geo::UploadPartitionRegistriesFinder carry the partition's replicable_name.
      def replicator_class
        if object.has_attribute?(:replicable_name)
          ::Gitlab::Geo::Replicator.for_replicable_name(object.replicable_name)
        else
          object.class.replicator_class
        end
      end
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
