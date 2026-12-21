# frozen_string_literal: true

module Ai
  module DapFactory
    # The enabled Software Factory of a project and the configuration of its pinned version.
    class EnabledConfiguration
      include ::Gitlab::Utils::StrongMemoize

      attr_reader :consumer

      def self.for_project(project)
        return unless ::Feature.enabled?(:ai_catalog_dap_factories, project)

        consumer = ::Ai::Catalog::ItemConsumer.enabled_software_factory_for(project)
        new(consumer) if consumer
      end

      def initialize(consumer)
        @consumer = consumer
      end

      def configuration
        version = consumer.pinned_version
        version && ::Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.load(version)
      end
      strong_memoize_attr :configuration

      def readable?
        configuration.present?
      end
    end
  end
end
