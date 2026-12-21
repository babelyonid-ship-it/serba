# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module DebianSigningKeys
      class Base < ::Mutations::ArtifactRegistry::Base # rubocop:disable GraphQL/GraphqlName -- abstract base; concrete mutations declare their own graphql_name
        include ::ArtifactRegistry::GatesGoDebianRpm
      end
    end
  end
end
