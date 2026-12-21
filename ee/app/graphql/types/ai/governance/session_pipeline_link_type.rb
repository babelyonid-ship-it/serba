# frozen_string_literal: true

module Types
  module Ai
    module Governance
      class SessionPipelineLinkType < SessionLinkBaseType # rubocop:disable Graphql/AuthorizeTypes -- parent field authorizes :read_agent_artifacts
        graphql_name 'AiGovernanceSessionPipelineLink'
        description 'Link between an AI governance session and a pipeline.'

        feature_category :compliance_management

        PRELOADS = [{ project: [:project_feature, :route, { namespace: :route }] }].freeze

        field :link_type, ::Types::Ai::DuoWorkflows::PipelineLinkTypeEnum,
          null: false,
          description: 'How the pipeline relates to the session.'

        field :pipeline, ::Types::Ci::PipelineType,
          null: true,
          description: 'Linked pipeline. Null when the current user cannot read the pipeline.'

        def pipeline
          ::Gitlab::Graphql::Loaders::BatchModelLoader.new(::Ci::Pipeline, object.pipeline_id, PRELOADS).find
        end
      end
    end
  end
end
