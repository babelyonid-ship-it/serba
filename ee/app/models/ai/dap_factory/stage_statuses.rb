# frozen_string_literal: true

module Ai
  module DapFactory
    # The status of each enabled stage of the Software Factory of a project, from the enabled Software Factory
    # version, or else from `.gitlab-dap-factory.yml`. The only reader of the stage-to-status map.
    class StageStatuses
      include ::Gitlab::Utils::StrongMemoize
      include ::Gitlab::Loggable

      def initialize(project)
        @project = project
      end

      def enabled_factory
        ::Ai::DapFactory::EnabledConfiguration.for_project(project)
      end
      strong_memoize_attr :enabled_factory

      def file_validation
        ::Ai::DapFactory::ConfigurationFile.new(project).sync_validation
      end
      strong_memoize_attr :file_validation

      def to_h
        names.keys.index_with { |key| status(key) }
      end
      strong_memoize_attr :to_h

      # @note The version keeps the spelling of publish time, so its names are spelled as the project spells them.
      #   The file validator already does that. Nil when the configuration cannot be read.
      def status(key)
        name = names[key]
        return name unless name && enabled_factory

        project_status_name(name)
      end

      private

      attr_reader :project

      def names
        return from_enabled_factory if enabled_factory

        order(file_stages.reject(&:skipped?).to_h { |stage| [stage.key, stage.status] })
      end
      strong_memoize_attr :names

      def from_enabled_factory
        unless enabled_factory.readable?
          ::Gitlab::AppJsonLogger.warn(build_structured_payload_labkit(
            Labkit::Fields::LOG_MESSAGE => 'Software Factory version cannot be read',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            Labkit::Fields::ADDITIONAL_DETAILS => 'enabled version has no readable configuration'))
          return {}
        end

        order(enabled_factory.configuration.stages.select(&:enabled?).to_h { |stage| [stage.key, stage.status] })
      end

      def file_stages
        file_validation&.configuration&.stages || []
      end

      def order(statuses)
        ::Gitlab::Ai::DapFactory::Stages::KEYS.filter_map do |key|
          [key, statuses[key]] if statuses[key].present?
        end.to_h
      end

      def project_status_name(name)
        ::WorkItems::Statuses::Finder.new(project.root_ancestor, { 'name' => name }).find_single_status&.name || name
      end
    end
  end
end
