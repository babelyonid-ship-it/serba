# frozen_string_literal: true

module EE
  module Gitlab
    module Ai
      module SoftwareFactory
        extend ActiveSupport::Concern

        class_methods do
          extend ::Gitlab::Utils::Override

          override :available?
          def available?(container)
            super && container.duo_features_enabled == true &&
              ::Gitlab::Llm::StageCheck.available?(container, :ai_catalog)
          end

          # @note The Factory Editor writes `schema: 2`, which only the backend behind `ai_catalog_dap_factories`
          #   accepts. With the flag off, Sync still reads the M1 file.
          def editor_available?(project)
            available?(project) && ::Feature.enabled?(:ai_catalog_dap_factories, project)
          end
        end
      end
    end
  end
end
