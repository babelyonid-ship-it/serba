# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class Database < Task
          def self.id
            'db'
          end

          def human_name
            'Databases'
          end

          def destination_path
            'db'
          end

          def cleanup_path
            'db'
          end

          private

          def target
            ::Gitlab::Backup::Cli::Targets::Database.new(context)
          end
        end
      end
    end
  end
end
