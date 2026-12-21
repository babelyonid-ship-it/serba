# frozen_string_literal: true

module API
  module Entities
    module Ci
      module JobRequest
        class JobInfo < Grape::Entity
          expose :id, documentation: { type: 'Integer', format: 'int64' }
          expose :name, documentation: { type: 'String' }
          expose :stage, documentation: { type: 'String' }
          expose :tag_list, documentation: { type: 'String', is_array: true, example: %w[docker ruby] } do |build|
            build.tag_list.sort
          end

          expose :retry, using: ::API::Entities::Ci::JobRequest::Retry do |build|
            ::Gitlab::Ci::Build::AutoRetry.new(build).settings.merge(count: build.retries_count)
          end

          expose :interruptible, documentation: { type: 'Boolean' }
          expose :allow_failure, documentation: {
            type: 'Boolean',
            desc: 'Value of `allow_failure`. `false` when the job uses `allow_failure:exit_codes`, unless ' \
              'it is a retry of a job that failed with one of those exit codes.'
          }

          expose :pipeline_id, documentation: { type: 'Integer', format: 'int64' }

          expose :project_id, documentation: { type: 'Integer', format: 'int64' }
          expose :project_name, documentation: { type: 'String' } do |build|
            build.project.name
          end
          expose :project_full_path, documentation: { type: 'String' } do |build|
            build.project.full_path
          end

          expose :namespace_id, documentation: { type: 'Integer', format: 'int64' } do |build|
            build.project.namespace_id
          end

          expose :root_namespace_id, documentation: { type: 'Integer', format: 'int64' } do |build|
            build.project.root_namespace.id
          end

          expose :organization_id, documentation: { type: 'Integer', format: 'int64' } do |build|
            build.project.organization_id
          end

          expose :instance_id, documentation: { type: 'String' }
          expose :instance_uuid, documentation: { type: 'String' }
          expose :user_id, documentation: { type: 'Integer', format: 'int64', nullable: true }
          expose :scoped_user_id, documentation: { type: 'Integer', format: 'int64', nullable: true }

          expose :time_in_queue_seconds, documentation: { type: 'Integer', nullable: true }
          expose :project_jobs_running_on_instance_runners_count, documentation: { type: 'String' }
          expose :queue_size, documentation: { type: 'Integer' }
          expose :queue_depth, documentation: { type: 'Integer' }
        end
      end
    end
  end
end
