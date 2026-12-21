# frozen_string_literal: true

module Mutations
  module Security
    module ScanProfiles
      class Run < BaseMutation
        graphql_name 'SecurityScanProfileRun'

        include FindsProject

        description 'Starts the whole-repository Business Logic scan on the default branch of a project, ' \
          'from the Business Logic scan profile applied to it.'

        authorize :apply_security_scan_profiles
        authorize_granular_token permissions: :apply_security_scan_profiles,
          boundary_argument: :project_path, boundary_type: :project

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        argument :project_path, GraphQL::Types::ID,
          required: true,
          description: 'Full path of the project to scan.'

        field :workflow, ::Types::Ai::DuoWorkflows::WorkflowType,
          null: true,
          description: 'Workflow of the scan that was started.',
          scopes: [:api, :ai_workflows]

        def resolve(project_path:)
          project = authorized_find!(project_path)

          result = ::Security::ScanProfiles::RunService.execute(project: project, current_user: current_user)

          {
            workflow: result.success? ? result.payload[:workflow] : nil,
            errors: result.success? ? [] : [result.message]
          }
        end
      end
    end
  end
end
