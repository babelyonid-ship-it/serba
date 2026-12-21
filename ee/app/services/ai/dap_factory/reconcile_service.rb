# frozen_string_literal: true

module Ai
  module DapFactory
    # Makes the triggers that one enabled factory manages match what the factory definition builds from the
    # project's configuration, keyed by `factory_key`, and records the definition version on each (ADR 005, ADR 008).
    # When it runs, and where the configuration comes from, are the caller's (#641244, #641246).
    class ReconcileService
      include ::Gitlab::Loggable
      include WriterLease

      TRIGGER_PERMISSIONS = %i[create_ai_flow_trigger update_ai_flow_trigger delete_ai_flow_trigger].freeze
      COMPARED_ATTRIBUTES = %i[description event_types filter ai_catalog_item_consumer_id status_on_finish
        ready_merge_requests_on_finish active goals factory_consumer_id factory_key factory_stage
        factory_definition_version].freeze
      CONFIGURATION = ::Gitlab::Ai::DapFactory::ProjectConfiguration
      # Ai::FlowTrigger rejects these actions for any flow other than Duo Developer.
      DEVELOPER_ONLY_MERGE_REQUEST_ACTIONS = %w[pipeline_failed].freeze
      DWS_CLIENT = ::Ai::DuoWorkflow::DuoWorkflowService::Client
      # Failure reasons are stored as strings. A transient one may pass on a later run.
      TRANSIENT_REASONS = [DWS_CLIENT::ERROR_REASON_SERVICE_UNAVAILABLE.to_s].freeze
      FLOW_NOT_ENABLED_REASON = 'flow_not_enabled'
      # The Stage's flow is gone or invalid, so its existing trigger would keep running the previous flow.
      PAUSING_REASONS = [FLOW_NOT_ENABLED_REASON, DWS_CLIENT::ERROR_REASON_INVALID_FLOW_CONFIG.to_s].freeze

      # @note Takes only a configuration that passed validation. There is no nil: a missing one must never read as
      #   "delete every managed trigger".
      def initialize(
        factory_consumer:, current_user:, configuration:, definition: ::Gitlab::Ai::DapFactory::Definition.current
      )
        raise ArgumentError, 'configuration must be a ProjectConfiguration' unless configuration.is_a?(CONFIGURATION)

        @factory_consumer = factory_consumer
        @project = factory_consumer.project
        @current_user = current_user
        @configuration = configuration
        @definition = definition
        @summary = {
          'adopted' => [], 'created' => [], 'updated' => [], 'deleted' => [], 'unchanged' => [], 'failed' => []
        }
      end

      def execute
        unless project && factory_consumer.software_factory? && factory_consumer.enabled?
          return error('The consumer is not a Software Factory enabled in a project. No triggers were changed.',
            :not_enabled)
        end

        unless ::Gitlab::Ai::SoftwareFactory.available?(project)
          return error('The Software Factory is not available for this project. No triggers were changed.',
            :unavailable)
        end

        unless TRIGGER_PERMISSIONS.all? { |permission| Ability.allowed?(current_user, permission, project) }
          return error('The user cannot manage flow triggers. No triggers were changed.', :forbidden)
        end

        with_writer_lease(project) { reconcile }
      end

      private

      attr_reader :factory_consumer, :project, :current_user, :configuration, :definition, :summary

      def reconcile
        # The association caches its first read, and a caller can reconcile one consumer object twice.
        existing = factory_consumer.factory_managed_triggers.reset.index_by(&:factory_key)
        desired = desired_triggers.index_by(&:factory_key)
        consumer_ids = FlowResolver.new(project).consumer_ids(desired.values.map(&:flow))
        developer_ids = developer_consumer_ids(consumer_ids.values)

        desired.each do |key, trigger|
          consumer_id = consumer_ids[trigger.flow]
          unless consumer_id
            name = flow_name(trigger.flow)
            next record_failure(key, "#{name} cannot run in this project.", FLOW_NOT_ENABLED_REASON,
              stage: trigger.factory_stage, trigger: existing[key], flow: name)
          end

          params = trigger_params(trigger, consumer_id, developer: developer_ids.include?(consumer_id))
          current = existing[key] || adoptable_trigger(trigger)
          current ? update_trigger(current, params) : create_trigger(params)
        end

        (existing.keys - desired.keys).each { |key| destroy_trigger(existing[key]) }

        finished
      end

      def desired_triggers
        ::Gitlab::Ai::DapFactory::TriggerBuilder.new(definition: definition, configuration: configuration,
          entry_work_item_type_ids: entry_work_item_type_ids).build
      end

      def entry_work_item_type_ids
        ::WorkItems::TypesFramework::Provider.new(project).persistable_ids_by_names(definition.entry_work_item_types)
      end

      def flow_name(flow)
        flow.is_a?(::Gitlab::Ai::DapFactory::Definition::Flow) ? flow.key : flow.to_s
      end

      # @note Adopts, by description, the triggers that today's Sync and dev-bureau's setup-factory made, until
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/641210. An external agent trigger would fail validation,
      #   and a scheduled flow must not be dismantled. An active match comes first, so an old inactive copy is not
      #   turned on while the trigger that runs today stays unmanaged.
      def adoptable_trigger(trigger)
        project.ai_flow_triggers.without_factory_consumer.with_catalog_item_consumer.not_triggered_on(:scheduled)
          .with_description(trigger.description).order_by_active_first.ordered_by_id.first
      end

      def developer_consumer_ids(consumer_ids)
        return Set.new if consumer_ids.empty?

        developer_items = ::Ai::Catalog::Item
          .with_foundational_flow_reference(::Ai::FlowTriggers::FixLoop.developer_reference).select(:id)
        ::Ai::Catalog::ItemConsumer.id_in(consumer_ids.uniq).for_item(developer_items).select(:id).map(&:id).to_set
      end

      def trigger_params(trigger, consumer_id, developer:)
        {
          description: trigger.description,
          event_types: trigger.event_types,
          filter: developer ? trigger.filter : without_developer_only_actions(trigger.filter),
          ai_catalog_item_consumer_id: consumer_id,
          status_on_finish: trigger.status_on_finish,
          ready_merge_requests_on_finish: trigger.ready_merge_requests_on_finish,
          active: true,
          goals: {},
          factory_consumer_id: factory_consumer.id,
          factory_key: trigger.factory_key,
          factory_stage: trigger.factory_stage,
          factory_definition_version: definition.version
        }
      end

      # @note A project's own Review flow then runs on requested changes only, as today's Sync and
      #   ProjectChecker#warn_fix_loop_not_applied describe, rather than failing to save.
      def without_developer_only_actions(filter)
        filter.to_h do |event, settings|
          next [event, settings] unless event == 'merge_request'

          rules = settings['rules'].map do |rule|
            next rule unless rule['field'] == 'action'

            rule.merge('value' => rule['value'] - DEVELOPER_ONLY_MERGE_REQUEST_ACTIONS)
          end

          [event, settings.merge('rules' => rules)]
        end
      end

      def create_trigger(params)
        result = ::Ai::FlowTriggers::CreateService.new(project: project, current_user: current_user).execute(params)
        record(result, 'created', params[:factory_key], stage: params[:factory_stage])
      end

      def update_trigger(trigger, params)
        current = COMPARED_ATTRIBUTES.index_with { |attribute| trigger.public_send(attribute) } # rubocop:disable GitlabSecurity/PublicSend -- a fixed list of attributes
        return summary['unchanged'] << trigger.factory_key if current == params

        bucket = trigger.factory_consumer_id ? 'updated' : 'adopted'
        result = ::Ai::FlowTriggers::UpdateService.new(project: project, current_user: current_user, trigger: trigger)
          .execute(params)
        # An adoptable trigger is not the factory's yet, so it is never paused.
        record(result, bucket, params[:factory_key], stage: params[:factory_stage],
          trigger: (trigger if trigger.factory_consumer_id))
      end

      def destroy_trigger(trigger)
        result = ::Ai::FlowTriggers::DestroyService.new(trigger: trigger, current_user: current_user).execute
        record(result, 'deleted', trigger.factory_key, stage: trigger.factory_stage)
      end

      def record(result, bucket, key, stage:, trigger: nil)
        return summary[bucket] << key if result.success?

        record_failure(key, result.message, result.reason, stage: stage, trigger: trigger)
      end

      def record_failure(key, message, reason, stage:, trigger: nil, flow: nil)
        reason = reason&.to_s
        log(message: 'Software Factory reconciler could not apply a trigger', factory_key: key,
          Labkit::Fields::ERROR_MESSAGE => message, Labkit::Fields::ERROR_TYPE => reason)
        paused = PAUSING_REASONS.include?(reason) && pause_trigger(trigger)
        failure = {
          'factory_key' => key, 'stage' => stage, 'message' => message, 'reason' => reason,
          'trigger_paused' => paused
        }
        failure['flow'] = flow if flow
        summary['failed'] << failure
      end

      def pause_trigger(trigger)
        return false unless trigger
        return true unless trigger.active?

        result = ::Ai::FlowTriggers::UpdateService.new(project: project, current_user: current_user, trigger: trigger)
          .execute(active: false)
        return true if result.success?

        log(message: 'Software Factory reconciler could not pause a trigger', factory_key: trigger.factory_key,
          Labkit::Fields::ERROR_MESSAGE => result.message, Labkit::Fields::ERROR_TYPE => result.reason)
        false
      end

      def finished
        return ServiceResponse.success(payload: { summary: summary }) if summary['failed'].empty?

        ServiceResponse.error(message: 'Some triggers could not be applied', reason: :partial,
          payload: { summary: summary, retryable: transient_failure? })
      end

      def transient_failure?
        summary['failed'].any? { |failure| TRANSIENT_REASONS.include?(failure['reason']) }
      end

      def error(message, reason)
        ServiceResponse.error(message: message, reason: reason, payload: { summary: summary })
      end

      def log(message:, **payload)
        ::Gitlab::AppJsonLogger.warn(
          build_structured_payload_labkit(
            Labkit::Fields::LOG_MESSAGE => message,
            Labkit::Fields::GL_PROJECT_ID => project.id,
            **payload
          )
        )
      end
    end
  end
end
