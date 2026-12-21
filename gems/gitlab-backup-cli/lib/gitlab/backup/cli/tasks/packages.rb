# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class Packages < Task
          def self.id
            'packages'
          end

          def human_name
            'Packages'
          end

          def destination_path
            'packages.tar.gz'
          end

          private

          def local
            Gitlab::Backup::Cli::Targets::Files.new(context, storage_path, excludes: ['tmp'])
          end

          def storage_path
            context.packages_path
          end
        end
      end
    end
  end
end
