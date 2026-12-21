# frozen_string_literal: true

module EE
  module Mcp
    module Tools
      module WorkItems
        module SaveWorkItemSavedViewService
          extend ::Gitlab::Utils::Override

          override :input_schema
          def input_schema
            super.deep_merge(
              properties: {
                filters: {
                  properties: {
                    health_status_filter: {
                      type: 'string',
                      enum: ::EE::Mcp::Tools::WorkItems::ListWorkItemsService::HEALTH_STATUS_VALUES
                    },
                    status: {
                      type: 'object',
                      properties: {
                        name: { type: 'string', description: 'Status name, for example "In progress".' }
                      },
                      required: %w[name],
                      additionalProperties: false
                    }
                  }
                }
              }
            )
          end
        end
      end
    end
  end
end
