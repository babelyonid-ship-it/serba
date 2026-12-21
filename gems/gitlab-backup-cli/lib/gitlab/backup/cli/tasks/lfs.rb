# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class Lfs < Task
          def self.id
            'lfs'
          end

          def human_name
            'LFS Objects'
          end

          def destination_path
            'lfs.tar.gz'
          end

          private

          def local
            Gitlab::Backup::Cli::Targets::Files.new(context, storage_path)
          end

          def storage_path
            context.ci_lfs_path
          end
        end
      end
    end
  end
end
