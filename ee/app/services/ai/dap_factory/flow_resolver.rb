# frozen_string_literal: true

module Ai
  module DapFactory
    # A flow of the factory definition is its foundational flow once the instance registers one, and until then the
    # AI Catalog flow that the definition names, in one of its projects, such as Triage and Relay (ADR 002, #643802).
    class FlowResolver
      MAX_NAMED_ITEMS = 10

      def initialize(project)
        @project = project
      end

      # @note Several items can match one flow, for example a foundational flow in each organization, so the
      #   project's enabled consumers are searched across all of them. A consumer blocked by the project's
      #   settings is skipped.
      def consumer_ids(flows)
        consumers_by_flow = flows.uniq.filter_map do |flow|
          candidates = candidate_items(flow)
          next unless candidates

          ids = candidates.is_a?(Array) ? candidates : candidates.select(:id)
          [flow, enabled_consumers.for_item(ids).order_by_id_asc.to_a]
        end.to_h
        ::Ai::Catalog::Preloaders::ItemConsumerPolicyPreloader.new(consumers_by_flow.values.flatten).execute

        consumers_by_flow.filter_map do |flow, consumers|
          consumer = consumers.find do |candidate|
            !candidate.blocked_by_settings_for?(project) && !candidate.third_party_flow_blocked_for?(project) &&
              !candidate.beta_flow_blocked_for?(project)
          end
          [flow, consumer.id] if consumer
        end.to_h
      end

      private

      attr_reader :project

      def candidate_items(flow)
        case flow
        when Integer then items.id_in(flow)
        when String then items.with_foundational_flow_reference(flow)
        when ::Gitlab::Ai::DapFactory::Definition::Flow then definition_flow_items(flow)
        else raise ArgumentError, "#{flow.inspect} is not a flow"
        end
      end

      def definition_flow_items(flow)
        if flow.foundational &&
            ::Ai::Catalog::FoundationalFlow.find_by_reference(flow.foundational) # rubocop:disable Gitlab/Ai/AvoidFoundationalFlowStringLookup -- the reference is data from the factory definition
          return items.with_foundational_flow_reference(flow.foundational)
        end

        return unless flow.catalog_projects

        owners = ::Project.where_full_path_in(flow.catalog_projects, preload_routes: false)

        # Read first, so the database does not check every consumer of a busy project against the items.
        items.for_project(owners).with_item_type(::Ai::Catalog::Item::FLOW_TYPE).with_name(flow.catalog_name)
          .select(:id).first(MAX_NAMED_ITEMS).map(&:id)
      end

      def enabled_consumers
        ::Ai::Catalog::ItemConsumer.for_projects(project).by_enabled(true)
      end

      def items
        ::Ai::Catalog::Item.not_deleted
      end
    end
  end
end
