# frozen_string_literal: true

module Gitlab
  module Backup
    module Cli
      module Tasks
        class TerraformState < Task
          def self.id
            'terraform_state'
          end

          def human_name
            'Terraform States'
          end

          def destination_path
            'terraform_state.tar.gz'
          end

          private

          def local
            Gitlab::Backup::Cli::Targets::Files.new(context, storage_path, excludes: ['tmp'])
          end

          def storage_path
            context.terraform_state_path
          end
        end
      end
    end
  end
end
