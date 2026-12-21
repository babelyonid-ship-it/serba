# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class Artifacts < Task
          def self.id
            'artifacts'
          end

          def human_name
            'Artifacts'
          end

          def destination_path
            'artifacts.tar.gz'
          end

          private

          def local
            Gitlab::Backup::Cli::Targets::Files.new(context, storage_path, excludes: ['tmp'])
          end

          def storage_path
            context.ci_job_artifacts_path
          end
        end
      end
    end
  end
end
