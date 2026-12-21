# frozen_string_literal: true

module Types
  module Ai
    module DapFactory
      class TriggersBuildStatusEnum < BaseEnum
        graphql_name 'DapFactoryTriggersBuildStatus'
        description 'Outcome of a triggers build of a Software Factory enabled in a project.'

        value 'APPLIED', value: ::Ai::DapFactory::ReconcileResult::APPLIED,
          description: 'Every trigger was built.'
        value 'PARTIAL', value: ::Ai::DapFactory::ReconcileResult::PARTIAL,
          description: 'Some triggers could not be built.'
        value 'FAILED', value: ::Ai::DapFactory::ReconcileResult::FAILED,
          description: 'Stopped before building any trigger.'
      end
    end
  end
end
