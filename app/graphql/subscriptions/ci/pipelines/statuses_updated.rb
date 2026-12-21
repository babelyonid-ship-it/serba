# frozen_string_literal: true

module Subscriptions
  module Ci
    module Pipelines
      class StatusesUpdated < ::Subscriptions::BaseSubscription
        include Gitlab::Graphql::Laziness

        rate_limit :ci_pipeline_statuses_subscription, scope: ->(_args, pipeline) { { project: pipeline.project } }
        coalesce

        argument :project_id,
          ::Types::GlobalIDType[::Project],
          required: false,
          description: 'Global ID of the project.'

        argument :project_full_path, GraphQL::Types::ID, # rubocop:disable Graphql/IDType -- This is a project full path, not a generic id.
          required: false,
          description: 'Full path of the project.'

        argument :sha,
          GraphQL::Types::String,
          required: false,
          description: 'Filter updates to pipelines run for the given commit SHA.'

        validates exactly_one_of: [:project_id, :project_full_path]

        payload_type Types::Ci::PipelineType

        # @note Subscribers by path share the topic of subscribers by ID, so one trigger reaches both. graphql-ruby
        #   also calls this on each update with the path the client sent, so follow redirects after a rename.
        def self.topic_for(arguments:, field:, scope:)
          path = arguments['projectFullPath']
          project = path && Project.find_by_full_path(path, follow_redirects: true)
          return super unless project

          by_id = arguments.except('projectFullPath').merge('projectId' => project.to_gid).sort.to_h
          super(arguments: by_id, field: field, scope: scope)
        end

        def authorized?(project_id: nil, project_full_path: nil, **_kwargs)
          return authorize_object_or_gid!(:read_pipeline, gid: project_id) if project_id

          auth_object = object.presence || Project.find_by_full_path(project_full_path)

          return unauthorized! if auth_object.nil?

          unauthorized! unless Ability.allowed?(current_user, :read_pipeline, auth_object)

          true
        end

        def update(project_id: nil, sha: nil, **)
          updated_pipeline = object

          return NO_UPDATE unless updated_pipeline
          # Path subscribers are not checked: the path they sent can be stale after a rename, and their topic
          # already matches the project (see .topic_for).
          return NO_UPDATE if project_id && updated_pipeline.project_id != project_id.model_id.to_i
          return NO_UPDATE unless sha.nil? || updated_pipeline.sha == sha

          updated_pipeline
        end
      end
    end
  end
end
