# frozen_string_literal: true

module Ai
  module DapFactory
    # Checks that a project can run one Software Factory version, and turns on the foundational flows it needs.
    # The triggers are built later by ReconcileWorker.
    class PrepareService
      include ::Gitlab::Utils::StrongMemoize

      # The project permissions Ai::Catalog::ItemConsumers::CreateService checks before it turns on a foundational flow.
      # It also checks read_ai_catalog_item on the flow.
      FLOW_PERMISSIONS = %i[create_ai_catalog_item_consumer create_ai_foundational_flow_item_consumer].freeze

      def initialize(project:, current_user:, version:)
        @project = project
        @current_user = current_user
        @version = version
      end

      # @note Writes nothing. On success the payload holds :flows_to_turn_on and :warnings.
      def check
        precondition_error || check_project
      end
      strong_memoize_attr :check

      def turn_on_flows
        result = check
        return result if result.error?

        result.payload[:flows_to_turn_on].each do |item|
          response = ::Ai::Catalog::ItemConsumers::CreateService.new(
            container: project, current_user: current_user, params: { item: item, kind: :direct }
          ).execute
          next if response.success? || response.reason == :already_configured

          return error(format(s_('DapSoftwareFactory|%{flow} could not be turned on: %{message}'),
            flow: item.name, message: Array(response.message).join(', ')))
        end

        result
      end

      private

      attr_reader :project, :current_user, :version

      def precondition_error
        unless ::Gitlab::Ai::SoftwareFactory.available?(project)
          return error(s_('DapSoftwareFactory|The Software Factory is not available for this project.'))
        end

        unless can_manage_triggers?
          return error(s_('DapSoftwareFactory|You cannot manage flow triggers in this project. Check that GitLab ' \
            'Duo Agent Platform is turned on and that you have permission to manage flow triggers.'))
        end

        return if configuration

        error(s_('DapSoftwareFactory|This Software Factory version cannot be read. Publish the Software Factory ' \
          'again.'))
      end

      def configuration
        version && ::Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.load(version)
      end
      strong_memoize_attr :configuration

      def check_project
        checker = ::Gitlab::Ai::DapFactory::ProjectConfiguration::ProjectChecker.new(configuration, project,
          definition: ::Gitlab::Ai::DapFactory::Definition.current)
        result = checker.check
        return error(result.errors.map(&:message)) unless result.valid?

        items = checker.flows_to_turn_on.index_with { |reference| foundational_item(reference) }
        flow_errors = items.filter_map { |reference, item| flow_error(reference, item) }
        return error(flow_errors) if flow_errors.any?
        return error_cannot_turn_on_flows(items.values) if items.any? && !can_turn_on_flows?(items.values)

        ServiceResponse.success(payload: {
          flows_to_turn_on: items.values, warnings: result.warnings.map(&:message).uniq
        })
      end

      def foundational_item(reference)
        items = ::Ai::Catalog::Item.not_deleted.with_foundational_flow_reference(reference)
        items.id_in(allowed_flow_ids).first || items.first
      end

      def flow_error(reference, item)
        return format(s_('DapSoftwareFactory|%{flow} is not available on this instance.'), flow: reference) unless item
        return if allowed_flow_ids.include?(item.id)

        format(s_('DapSoftwareFactory|%{flow} is not allowed by the top-level group settings, so it cannot be ' \
          'turned on.'), flow: item.name)
      end

      def can_turn_on_flows?(items)
        FLOW_PERMISSIONS.all? { |permission| Ability.allowed?(current_user, permission, project) } &&
          items.all? { |item| Ability.allowed?(current_user, :read_ai_catalog_item, item) }
      end

      def error_cannot_turn_on_flows(items)
        error(format(s_('DapSoftwareFactory|The Software Factory needs %{flows} turned on, and you do not have ' \
          'permission to turn on foundational flows in this project.'), flows: items.map(&:name).join(', ')))
      end

      def allowed_flow_ids
        project.enabled_flow_catalog_item_ids
      end
      strong_memoize_attr :allowed_flow_ids

      def can_manage_triggers?
        ReconcileService::TRIGGER_PERMISSIONS.all? { |permission| Ability.allowed?(current_user, permission, project) }
      end

      def error(messages)
        ServiceResponse.error(message: Array(messages))
      end
    end
  end
end
