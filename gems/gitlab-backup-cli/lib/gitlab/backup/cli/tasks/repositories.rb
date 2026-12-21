# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class Repositories < Task
          def self.id
            'repositories'
          end

          def human_name
            'Repositories'
          end

          def destination_path
            'repositories'
          end

          def destination_optional
            true
          end

          private

          def target
            Gitlab::Backup::Cli::Targets::Repositories.new(context)
          end
        end
      end
    end
  end
end
