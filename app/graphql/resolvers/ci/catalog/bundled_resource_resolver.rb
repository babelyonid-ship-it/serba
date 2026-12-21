# frozen_string_literal: true

module Resolvers
  module Ci
    module Catalog
      class BundledResourceResolver < BaseResolver
        type ::Types::Ci::Catalog::BundledResourceType, null: true

        argument :server_fqdn, GraphQL::Types::String,
          required: true,
          description: 'FQDN of the GitLab instance that maintains the bundled catalog resource.'

        argument :full_path, GraphQL::Types::ID,
          required: true,
          description: 'Full path of the bundled catalog resource (for example, `components/sast`).'

        def resolve(server_fqdn:, full_path:)
          return unless Feature.enabled?(:ci_catalog_bundled_components, current_user)

          ::Ci::Catalog::BundledResource.find_bundled_resource(server_fqdn: server_fqdn, full_path: full_path)
        end
      end
    end
  end
end
