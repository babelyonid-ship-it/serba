# frozen_string_literal: true

module Ai
  module Catalog
    module SoftwareFactories
      class DestroyService < Ai::Catalog::Items::BaseDestroyService
        def initialize(project:, current_user:, params:, lease_held: false)
          @lease_held = lease_held
          super(project: project, current_user: current_user, params: params)
        end

        private

        attr_reader :lease_held

        def valid?
          super && item.software_factory?
        end

        def error_no_item
          error('Software Factory not found')
        end

        def destroy_item_consumer
          consumer = project.ai_catalog_item_consumers.for_item(item).first

          return ServiceResponse.success unless consumer

          Ai::Catalog::ItemConsumers::DestroyService.new(consumer, current_user, lease_held: lease_held).execute
        end

        # @note Always soft deleted, even when no project enabled it, so its published versions are kept.
        def destroy_item_with_strategy
          item.soft_delete ? success : error(item.errors.full_messages)
        end
      end
    end
  end
end
