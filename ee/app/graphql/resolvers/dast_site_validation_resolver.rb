# frozen_string_literal: true

module Resolvers
  class DastSiteValidationResolver < BaseResolver
    authorize_granular_token permissions: :read_on_demand_dast_scan, boundary: :itself, boundary_type: :project

    alias_method :project, :object

    type Types::DastSiteValidationType.connection_type, null: true

    argument :normalized_target_urls, [GraphQL::Types::String],
      required: false,
      description: 'Normalized URL of the target to be scanned.'

    argument :status, Types::DastSiteValidationStatusEnum,
      required: false,
      description: 'Status of the site validation.'

    def resolve(**args)
      DastSiteValidationsFinder
        .new(project_id: project.id, url_base: args[:normalized_target_urls], state: args[:status], most_recent: true)
        .execute
        .preload_project
    end
  end
end
