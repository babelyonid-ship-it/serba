# frozen_string_literal: true

module Ai
  class ModelBoundary
    class RosterService
      Entry = Struct.new(:base_model, :name, :family, :developer, :developer_country, :providers, :cost,
        :status, :rule, :set_by, keyword_init: true)

      def initialize(chain, current_user, parser: nil)
        @chain = chain
        @current_user = current_user
        @parser = parser
      end

      def execute
        return forbidden_error unless ::Ai::ModelBoundary::LevelAccess.permitted?(@current_user, @chain.level)

        parser = @parser || ::Ai::ModelSelection::ModelDefinitions.fetch(@current_user).parser
        return ServiceResponse.error(message: 'The model catalog is unavailable.') unless parser&.gitlab_models_by_ref

        entries = hosted_models(parser).group_by { |model| model[:base_model] }.map do |base_model, variants|
          entry_for(base_model, variants)
        end

        ServiceResponse.success(payload: entries)
      end

      private

      # @note The gateway's load-balanced pseudo-models (prefixed `__default__`) aren't models: their provider is
      #   "Multiple providers", and the gateway checks the real model each request runs on.
      def hosted_models(parser)
        parser.gitlab_models_by_ref.values.select do |model|
          model[:model_provider] && model[:base_model] &&
            !model[:ref].to_s.start_with?(::Ai::DuoWorkflows::ModelMetadata::ROUTED_REF_PREFIX)
        end
      end

      # @note Catalog names carry the provider of one variant, for example "Claude Opus 5 - Bedrock".
      def display_name(model)
        model[:name].delete_suffix(" - #{model[:model_provider]}")
      end

      def entry_for(base_model, variants)
        model = variants.first
        providers = variants.filter_map { |variant| variant[:model_provider] }.uniq.sort
        rule = @chain.blocking_rule(
          base_model: base_model, family: model[:family],
          developer_country: model[:developer_country], providers: providers
        )

        Entry.new(
          base_model: base_model, name: display_name(model), family: model[:family], developer: model[:developer],
          developer_country: model[:developer_country], providers: providers, cost: model[:cost_indicator],
          status: rule ? 'blocked' : 'allowed', rule: rule&.rule, set_by: rule&.set_by
        )
      end

      def forbidden_error
        ServiceResponse.error(message: _('You are not authorized to perform this action'), reason: :forbidden)
      end
    end
  end
end
