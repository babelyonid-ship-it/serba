# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class CiSecureFiles < Task
          def self.id
            'ci_secure_files'
          end

          def human_name
            'CI Secure Files'
          end

          def destination_path
            'ci_secure_files.tar.gz'
          end

          private

          def local
            Gitlab::Backup::Cli::Targets::Files.new(context, storage_path, excludes: ['tmp'])
          end

          def storage_path
            context.ci_secure_files_path
          end
        end
      end
    end
  end
end
