# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      class CreateService < ::BaseContainerService
        include EventsTracking
        include ::Ai::Catalog::Loggable

        MAX_SERVICE_NAME_LENGTH = 90
        SERVICE_ACCOUNT_ACCESS_LEVEL = ::Gitlab::Access::DEVELOPER
        ITEM_TYPE_CREATE_PERMISSIONS = {
          agent: :create_ai_catalog_agent_item_consumer,
          flow: :create_ai_catalog_flow_item_consumer,
          third_party_flow: :create_ai_catalog_third_party_flow_item_consumer,
          skill: :create_ai_catalog_skill_item_consumer,
          software_factory: :create_ai_catalog_software_factory_item_consumer,
          foundational_agent: nil
        }.freeze
        SERVICE_ACCOUNT_UNIQUE_INDEX = 'index_ai_catalog_item_consumers_on_service_account_id_unique'
        SOFTWARE_FACTORY_UNIQUE_INDEX = 'idx_ai_catalog_item_consumers_on_project_id_software_factory'

        def initialize(container:, current_user: nil, params: {}, authorization_context: nil)
          super(container: container, current_user: current_user, params: params)

          @authorization_context = authorization_context
          validate_authorization_context!
        end

        def execute
          # Before auto-resolve, so a refused project creates no group consumer or service account.
          return validation_error if enables_deleted_item?

          parent_error = resolve_parent_item_consumer
          return parent_error if parent_error

          error_response = validate_and_prepare
          return error_response if error_response

          add_service_account_result = create_service_account_result = create_item_consumer_result = nil
          project_member = item_consumer = service_account_response = nil
          replaced_consumer = existing_group_direct_consumer if replace_direct_group_consumer_with_inheritance?

          ApplicationRecord.transaction do
            revoke_replaced_autonomous_accounts(replaced_consumer)
            replaced_consumer&.destroy!

            create_service_account_result, service_account_response = create_service_account
            raise ActiveRecord::Rollback if create_service_account_result == :failure

            create_item_consumer_result, item_consumer = create_item_consumer(service_account_response)
            raise ActiveRecord::Rollback if create_item_consumer_result == :failure

            add_service_account_result, project_member = add_service_account_to_project
            raise ActiveRecord::Rollback if add_service_account_result == :failure
          end

          if create_service_account_result == :failure
            return error(service_account_response, reason: @service_account_failure_reason)
          end

          return error_creating(project_member) if add_service_account_result == :failure
          return error_creating(item_consumer) if create_item_consumer_result == :failure

          if replaced_consumer
            # A direct group consumer never has triggers.
            track_item_consumer_event(replaced_consumer, 'delete_ai_catalog_item_consumer', [])
          end

          track_item_consumer_event(item_consumer, 'create_ai_catalog_item_consumer', item_consumer.flow_triggers)
          send_audit_events(
            item_consumer,
            audit_event_name,
            author: audit_author,
            additional_details: audit_details
          )
          audit_system_provisioned_membership(project_member)
          audit_inherited_enablement_in_descendants(item_consumer)
          sync_flow_schedules(item_consumer)
          add_service_account_to_inherited_projects(item_consumer)
          audit_provisioned_service_account(item_consumer, service_account_response, create_service_account_result)
          audit_provisioned_service_account(
            item_consumer, @autonomous_service_account, :success, access_level: @autonomous_service_account_access_level
          )
          reconcile_software_factory(item_consumer)

          ServiceResponse.success(payload: { item_consumer: item_consumer, warnings: Array(@warnings) })
        end

        private

        attr_reader :authorization_context

        def resolve_parent_item_consumer
          # When creating a project-level item consumer, a parent group-level item consumer is required.
          # If one is not explicitly provided, we attempt to auto-resolve it by looking for an existing
          # group item consumer or creating one by recursively calling this service with the project's
          # top-level group as the container.
          #
          # Since the user may not have permissions on the top-level group directly, we pass
          # `authorization_container` set to the project, so authorization is checked against
          # the project rather than the group.
          return unless should_auto_resolve_parent_item_consumer?

          resolve_result = auto_resolve_parent_item_consumer
          return resolve_result if resolve_result.error?

          params[:parent_item_consumer] = resolve_result.payload[:item_consumer]
          nil
        end

        strong_memoize_attr def validation_error
          return error_not_project_or_top_level_group unless for_project_or_top_level_group?
          return error_project_must_belong_to_a_group if project_container? && !top_level_group.is_a?(Group)

          inheritance_error = inheritance_validation_error
          return inheritance_error if inheritance_error

          provisioning_error = project_provisioning_authorization_validation_error
          return provisioning_error if provisioning_error
          return error_item_deleted if enables_deleted_item?

          return error_parent_item_consumer_not_passed if project_item_without_parent_item_consumer?
          return error_version_not_released if requested_version_invalid?
          return error_no_pinned_version_prefix if pinned_version_prefix.nil? && !nil_version_pin_enforced?
          return error_foundational_flow_triggers_not_allowed if foundational_flow_with_user_triggers?

          error_flow_triggers_not_allowed if flow_triggers_not_allowed?
        end

        def inheritance_validation_error
          return error_inheritance_feature_disabled if inheritance_kind? && !inheritance_feature_enabled?
          return error_foundational_flow_inheritance_not_supported if inheritance_kind? && item.foundational_flow?
          return error_software_factory_inheritance_not_supported if inheritance_kind? && item.software_factory?

          if replace_direct_group_consumer_with_inheritance? && params[:replace_existing_direct_configurations] != true
            return error_replace_existing_direct_configurations_not_confirmed
          end

          error_already_inherited_from_group if already_inherited_from_group?
        end

        def project_provisioning_authorization_validation_error
          if system_provisioned?
            failure_reason = authorization_context.item_consumer_failure_reason(
              container: container,
              item: item,
              parent_consumer: parent_item_consumer
            )
            return error_no_permissions(reason: failure_reason) if failure_reason
          else
            return error_no_permissions unless can_enable_item?
            return error_item_unavailable unless item_type_allowed?(authorization_container)
            return error_foundational_flow_not_in_allowlist if foundational_flow_not_in_allowlist?
          end

          nil
        end

        def audit_event_name
          "enable_ai_catalog_#{item.item_type}"
        end

        def parent_item_consumer_service_account
          parent_item_consumer&.service_account
        end

        def parent_item_consumer
          params[:parent_item_consumer]
        end

        def requires_parent_item_consumer?
          project.present?
        end

        def nil_version_pin_enforced?
          container.is_a?(Project) && item.project_id.present? && container.id == item.project_id
        end
        strong_memoize_attr :nil_version_pin_enforced?

        # @note Checked before the parent group consumer is created, so a refused enable leaves no group consumer.
        # @return [Boolean]
        def another_software_factory_enabled?
          item.software_factory? && allowed? &&
            ::Ai::Catalog::ItemConsumer.other_software_factory_enabled?(project_id: project.id, item_id: item.id)
        end
        strong_memoize_attr :another_software_factory_enabled?

        def project_item_without_parent_item_consumer?
          requires_parent_item_consumer? && parent_item_consumer.nil?
        end

        # @note Built only for a user who may enable the factory, so a refused user learns nothing about the project.
        def software_factory_preparation
          return unless item.software_factory? && project_container? && allowed?
          return if software_factory_version_missing?

          ::Ai::DapFactory::PrepareService.new(
            project: project, current_user: current_user, version: item.resolve_version(pinned_version_prefix)
          )
        end
        strong_memoize_attr :software_factory_preparation

        def software_factory_version_missing?
          requested_version_invalid? || (pinned_version_prefix.nil? && !nil_version_pin_enforced?)
        end

        def software_factory_error
          return unless project_container?
          return error_another_software_factory_enabled if another_software_factory_enabled?

          result = software_factory_preparation&.check
          result if result&.error?
        end
        strong_memoize_attr :software_factory_error

        def validate_and_prepare
          validation_error || prepare_software_factory
        end

        def prepare_software_factory
          return software_factory_error if software_factory_error
          return unless software_factory_preparation

          result = software_factory_preparation.turn_on_flows
          return result if result.error?

          add_warnings(result.payload[:warnings])
          nil
        end

        def add_warnings(messages)
          @warnings = Array(@warnings) + messages
        end

        def reconcile_software_factory(item_consumer)
          return unless software_factory_preparation

          ::Ai::DapFactory::ReconcileWorker.perform_async(item_consumer.id, current_user.id)
        end

        def flow_triggers_not_allowed?
          # trigger_goals is listed so a goal sent here is refused, not dropped in silence.
          return unless params[:trigger_types] || params[:trigger_filter] || params[:trigger_goals]

          group_container? && !inheritance_kind?
        end

        def foundational_flow_not_in_allowlist?
          return false unless item.foundational_flow?

          container.enabled_flow_catalog_item_ids.exclude?(item.id)
        end

        def foundational_flow_with_user_triggers?
          item.foundational_flow? && params[:trigger_types].present?
        end

        def create_item_consumer(service_account)
          return [:success, @healed_consumer] if @healed_consumer

          # The enabled setting is not currently used, so always set new records as enabled.
          # https://gitlab.com/gitlab-org/gitlab/-/issues/553912#note_2706802395
          params.merge!(
            project: project,
            group: group,
            service_account: service_account,
            enabled: true,
            pinned_version_prefix: pinned_version_prefix
          )
          prepare_trigger_params

          item_consumer_params = params.except(
            :authorization_container, :pinned_version, :replace_existing_direct_configurations
          )
          item_consumer = ::Ai::Catalog::ItemConsumer.new(item_consumer_params)
          # Built before saving so the nested trigger exists and can be handed its
          # own account.
          # On a provisioning refusal, we drop the trigger and keep
          # the consumer unless the account already exists
          # and only its membership failed
          return [:failure, item_consumer] unless provision_autonomous_service_account(item_consumer)
          return [:success, item_consumer] if item_consumer.save

          [:failure, item_consumer]
        rescue ActiveRecord::RecordNotUnique => e
          if e.message.include?(SOFTWARE_FACTORY_UNIQUE_INDEX)
            item_consumer.errors.add(:base, s_('AICatalog|Only one Software Factory can be enabled in a project'))
          elsif e.message.include?(SERVICE_ACCOUNT_UNIQUE_INDEX)
            # A concurrent request reused the same unused service account first
            item_consumer.errors.add(:base, s_('AICatalog|The service account is already in use. Try again.'))
          else
            raise
          end

          [:failure, item_consumer]
        end

        def create_service_account
          # In case we don't need to create the service account (because this is not group level), we should return
          # no_op, and continue creating the item consumer.
          return [:no_op, nil] if group.nil? || !(item.flow? || item.third_party_flow?)

          # Creating a group inheritance consumer when the group has an existing direct consumer
          # reuses the direct record's service account
          if replace_direct_group_consumer_with_inheritance? && existing_group_direct_consumer.service_account
            return [:no_op, existing_group_direct_consumer.service_account]
          end

          orphan_consumer = find_orphan_group_consumer
          if orphan_consumer
            response = provision_service_account
            return service_account_failure(response) if response.error?

            new_service_account = response.payload[:user]
            unless orphan_consumer.update(service_account: new_service_account)
              return [:failure, orphan_consumer.errors.full_messages]
            end

            @healed_consumer = orphan_consumer
            return [:success, new_service_account]
          end

          reusable_service_account = find_reusable_service_account
          return [:no_op, reusable_service_account] if reusable_service_account

          response = provision_service_account
          return service_account_failure(response) if response.error?

          [:success, response.payload[:user]]
        end

        def service_account_failure(response)
          ai_catalog_logger.context(item: item).error(
            message: 'Failed to create service account',
            service_account_username: service_account_username,
            error_message: response.message
          )
          @service_account_failure_reason = response.reason

          [:failure, response.message]
        end

        def find_orphan_group_consumer
          return unless item.flow? || item.third_party_flow?
          return if inheritance_kind?

          # Scoped to (group_id, ai_catalog_item_id) and filtered to direct records, which is
          # unique per the validate_item_uniqueness validator, so this matches
          # at most one row. Both the group and item columns are indexed (index_ai_catalog_item_consumers_on_group_id
          # and index_ai_catalog_item_consumers_on_ai_catalog_item_id), so the planner
          # can resolve the predicate from a tiny seek without scanning service_account_id.
          # rubocop:disable CodeReuse/ActiveRecord -- narrow self-heal query scoped to group + item + direct kind
          group.ai_catalog_item_consumers
            .for_item(item.id)
            .direct
            .where(service_account_id: nil)
            .first
          # rubocop:enable CodeReuse/ActiveRecord
        end

        def find_reusable_service_account
          unless Feature.enabled?(:reuse_suffixed_ai_catalog_service_accounts, top_level_group)
            return find_unused_base_service_account
          end

          find_unused_service_account&.tap { |service_account| refresh_service_account_profile(service_account) }
        end

        def find_unused_base_service_account
          service_account = group.service_accounts.find_by_username(service_account_username)
          return if service_account.nil? || ::Ai::Catalog::ItemConsumer.for_service_account(service_account).exists?

          service_account
        end

        # Flows with the same name share accounts, so a reused account can show another flow's name and avatar.
        def refresh_service_account_profile(service_account)
          attributes = { name: service_account_name }
          attributes[:avatar] = service_account_avatar if avatar_kind_changed?(service_account)
          return if service_account.update(attributes)

          log_error("Failed to refresh reused service account '#{service_account.username}': " \
            "#{service_account.errors.full_messages.to_sentence}")
        end

        # Custom flows pick a random avatar, so keep the current one unless it comes from another kind of flow.
        def avatar_kind_changed?(service_account)
          return false unless service_account_avatar

          avatar_kind(service_account.avatar_identifier) != avatar_kind(File.basename(service_account_avatar.path))
        end

        def avatar_kind(filename)
          filename.to_s.sub(/\Acustom-flow-\d+\.png\z/, 'custom-flow')
        end

        def find_unused_service_account
          ::Ai::Catalog::ItemConsumer
            .unused_service_accounts_named(group.service_accounts, service_account_username)
            .first
        end

        def provision_service_account
          return service_account_rate_limited_error if service_account_creation_throttled?

          ::Namespaces::ServiceAccounts::GroupCreateService.new(
            current_user,
            service_account_params,
            uniquify_provided_username: true
          ).execute
        end

        def service_account_params
          {
            namespace_id: group.id,
            name: service_account_name,
            username: service_account_username,
            avatar: service_account_avatar,
            organization_id: group.organization_id,
            composite_identity_enforced: true,
            skip_ai_prefix_validation: true,
            skip_owner_check: true
          }
        end
        strong_memoize_attr :service_account_params

        def service_account_creation_throttled?
          ::Gitlab::ApplicationRateLimiter.throttled?(
            :ai_catalog_service_account_creation, scope: { group: top_level_group }
          )
        end

        def service_account_rate_limited_error
          ServiceResponse.error(
            message: s_('AICatalog|Too many service accounts were created for flows in this group. Try again later.'),
            reason: :rate_limited
          )
        end

        # @note A direct project membership keeps its role, so a deliberate change in the project isn't overridden.
        def keep_service_account_role?(service_account)
          project.team.has_user?(service_account) ||
            project.team.member?(service_account, SERVICE_ACCOUNT_ACCESS_LEVEL)
        end

        def add_service_account_to_project
          return [:no_op, nil] unless project_container?
          return [:no_op, nil] unless item.flow? || item.third_party_flow?

          service_account = parent_item_consumer_service_account
          return [:no_op, nil] if keep_service_account_role?(service_account)

          project_member = project.team.add_member(
            service_account, SERVICE_ACCOUNT_ACCESS_LEVEL,
            current_user: membership_creator, skip_authorization: true,
            immediately_sync_authorizations: sync_authorizations_immediately?
          )

          unless project_member.present? && project_member.persisted? && project_member.errors.empty?
            return [:failure, project_member.presence]
          end

          # The membership check above runs before the row exists, and SafeRequestLoader caches that
          # miss as NO_ACCESS for the rest of the request. Those same callers would otherwise read
          # the stale 0 and fail their permission checks.
          # See https://gitlab.com/gitlab-org/gitlab/-/merge_requests/254154
          project.team.purge_member_access_cache_for_user_id(service_account.id)

          return [:created, project_member] if project_member.previously_new_record?

          [:no_op, nil]
        end

        # The Duo workspace project is created and then used within the same request from
        # ee/app/services/ee/integrations/slack_events/app_mentioned_service.rb
        def sync_authorizations_immediately?
          project.path == ::Ai::Messaging::WorkspaceProjectService::PROJECT_PATH
        end

        def prepare_trigger_params
          # Deleted first: a key that survives the early returns below reaches
          # ItemConsumer.new, which has no such attribute.
          trigger_types = params.delete(:trigger_types)
          trigger_filter = params.delete(:trigger_filter)
          trigger_goals = params.delete(:trigger_goals)

          return if group_container? && !inheritance_kind?
          return if system_provisioned?

          if item.foundational_flow?
            flow_definition = ::Ai::Catalog::FoundationalFlow[item.foundational_flow_reference]
            return unless flow_definition&.triggers&.any?

            trigger_types = flow_definition.triggers
            # Default to the flow's default_trigger_filter when the caller passes none,
            # as SyncFoundationalFlowsService#build_trigger_params does.
            trigger_filter ||= flow_definition.default_trigger_filter
          else
            return if trigger_types.nil?

            trigger_types = trigger_types.map { |type| ::Ai::FlowTrigger::EVENT_TYPES[type.to_sym] }
          end

          params[:flow_triggers_attributes] = [{
            project: project,
            group: group,
            description: trigger_description,
            event_types: trigger_types,
            filter: trigger_filter || {},
            goals: trigger_goals || {}
          }]
        end

        def trigger_description
          "Auto-created triggers for #{item.name}"
        end

        # @note add_service_account_to_project runs later in this transaction. The dedicated account has to match.
        def shared_account_access_level_after_grant(item_consumer)
          return SERVICE_ACCOUNT_ACCESS_LEVEL unless keep_service_account_role?(item_consumer.active_service_account)

          item_consumer.active_service_account_access_level(project)
        end

        def audit_inherited_enablement_in_descendants(item_consumer)
          return unless item_consumer.inheritance? && item_consumer.group_id

          author_id = audit_author&.id
          return unless author_id

          group_id = item_consumer.group_id
          item_id = item_consumer.ai_catalog_item_id
          event_name = audit_event_name
          pinned_version = item_consumer.pinned_version_prefix
          enabled_at = item_consumer.created_at.iso8601(6)
          ip_address = ::Gitlab::RequestContext.instance.client_ip

          item_consumer.run_after_commit_or_now do
            ::Ai::Catalog::ItemConsumers::AuditInheritedEnablementWorker.perform_async(
              author_id, group_id, item_id, event_name,
              { 'pinned_version' => pinned_version, 'created_at' => enabled_at, 'ip_address' => ip_address }
            )
          end
        end

        def add_service_account_to_inherited_projects(item_consumer)
          return unless item_consumer.inheritance? && item_consumer.service_account_id

          user_id = current_user.id

          item_consumer.run_after_commit_or_now do
            ::Ai::Catalog::AddInheritedServiceAccountMembersToHierarchyWorker.perform_async(user_id, id)
          end
        end

        # @note The replaced project configurations and their triggers are deleted by cascade.
        def revoke_replaced_autonomous_accounts(replaced_consumer)
          return unless replaced_consumer

          ::Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker.revoke_after_commit(
            current_user.id, replaced_consumer.child_item_consumers
          )
        end

        def sync_flow_schedules(item_consumer)
          item_consumer.flow_triggers.each do |trigger|
            sync_result = ::Ai::FlowSchedules::SyncFromTriggerService.new(trigger: trigger).execute
            next unless sync_result.error?

            ai_catalog_logger.context(consumer: item_consumer).error(
              message: 'Failed to sync flow schedule for item consumer',
              flow_trigger_id: trigger.id,
              error_message: sync_result.message
            )
          end
        end

        def audit_provisioned_service_account(
          item_consumer, service_account, result, access_level: SERVICE_ACCOUNT_ACCESS_LEVEL
        )
          return unless result == :success
          return if service_account.nil?

          ServiceAccountProvisionedAuditor.new(
            current_user: current_user,
            service_account: service_account,
            item: item,
            item_consumer: item_consumer,
            access_level: access_level
          ).audit
        end

        # A scheduled automation cannot use the consumer's shared account: that one
        # has composite identity enforced, which an unattended run cannot use.
        #
        # Returns true when the enablement may continue, false when it must roll back.
        #
        # A refusal that created nothing drops the trigger rather than the enablement:
        # the consumer and its shared account are usable without it. Keeping the trigger
        # inactive is not an option, since an autonomous one requires an account
        # (Ai::FlowTrigger validation). A failure after the account exists has to roll
        # back otherwise the account outlives the trigger it was created, for with
        # nothing left pointing at it.
        def provision_autonomous_service_account(item_consumer)
          trigger = item_consumer.flow_triggers.find(&:autonomous_only?)
          return true unless trigger

          if project.nil?
            item_consumer.errors.add(:base, _('Scheduled automations are not supported for group configurations'))

            return false
          end

          access_level = shared_account_access_level_after_grant(item_consumer)
          response = ::Ai::FlowTriggers::ProvisionAutonomousServiceAccountService.new(
            project: project,
            current_user: current_user,
            item_consumer: item_consumer,
            description: trigger_description,
            access_level: access_level,
            audit: false
          ).execute

          if response.error?
            ai_catalog_logger.context(consumer: item_consumer).error(
              message: 'Failed to provision an autonomous service account',
              error_message: response.message
            )

            if response.reason == ::Ai::FlowTriggers::ProvisionAutonomousServiceAccountService::
              ERROR_REASON_MEMBERSHIP_FAILED
              item_consumer.errors.add(:base, response.message)

              return false
            end

            add_warnings(["The scheduled automation was not created. #{response.message}"])
            item_consumer.flow_triggers.delete(trigger)

            return true
          end

          @autonomous_service_account = response.payload[:service_account]
          @autonomous_service_account_access_level = access_level
          trigger.autonomous_service_account = @autonomous_service_account

          true
        end

        def service_account_name
          name = item.name
          name = "Duo #{name}" if item.foundational_flow_reference.present?

          name[0, MAX_SERVICE_NAME_LENGTH]
        end

        def service_account_username
          prefix = item.foundational_flow_reference.present? ? "duo" : "ai"
          "#{prefix}-#{item.name}-#{group.name}".parameterize
        end

        def service_account_avatar
          Ai::Avatars::LoadService.new(item).execute
        end
        strong_memoize_attr :service_account_avatar

        def for_project_or_top_level_group?
          project || group&.root?
        end

        def inheritance_kind?
          params[:kind].to_s == 'inheritance'
        end

        def inheritance_feature_enabled?
          Feature.enabled?(:ai_catalog_group_inherited_consumers, top_level_group)
        end

        def already_inherited_from_group?
          return false unless project_container?
          return false unless inheritance_feature_enabled?

          top_level_group.ai_catalog_item_consumers.for_item(item.id).inheritance.exists?
        end

        def existing_group_direct_consumer
          group.ai_catalog_item_consumers.for_item(item.id).direct.first
        end
        strong_memoize_attr :existing_group_direct_consumer

        def replace_direct_group_consumer_with_inheritance?
          inheritance_kind? && group_container? && existing_group_direct_consumer.present?
        end

        def top_level_group
          container.root_ancestor
        end

        def item
          params[:item]
        end

        def pinned_version_prefix
          return if nil_version_pin_enforced?

          return resolved_requested_version.version if resolved_requested_version&.released?

          latest_released_version = item.latest_released_version

          return latest_released_version.version if latest_released_version

          # TODO: Remove the below when we can rely on all items having a `latest_released_version`
          # after the data migration of https://gitlab.com/gitlab-org/gitlab/-/issues/572145
          latest_released_version = item.versions.where.not(release_date: nil).order(id: :desc).take # rubocop:disable CodeReuse/ActiveRecord -- Can be removed after https://gitlab.com/gitlab-org/gitlab/-/issues/572145
          latest_released_version&.version
        end
        strong_memoize_attr :pinned_version_prefix

        def resolved_requested_version
          return unless params[:pinned_version]

          item.resolve_version(params[:pinned_version], track_missing: false)
        end
        strong_memoize_attr :resolved_requested_version

        def requested_version_invalid?
          params[:pinned_version].present? && !resolved_requested_version&.released?
        end

        def error_creating(record)
          return error('Failed to enable agent or flow') if record.nil?

          # Nested flow trigger errors use the trigger's own message, without the "Flow triggers" prefix.
          messages = record.errors.map do |error|
            trigger_error = error.try(:inner_error) if error.attribute.to_s.start_with?('flow_triggers')
            (trigger_error || error).full_message
          end.presence || ['Failed to enable agent or flow']

          if already_configured_error?(record)
            return ServiceResponse.error(message: messages, reason: :already_configured)
          end

          error(messages)
        end

        def already_configured_error?(record)
          record.errors.of_kind?(:base, _('Agent or flow already enabled')) ||
            record.errors.of_kind?(
              :base, s_('AICatalog|An agent or flow can only be enabled once per group or project')
            )
        end

        # System-provisioned calls must use the existing root-group consumer from their trusted context.
        def should_auto_resolve_parent_item_consumer?
          return false if system_provisioned?

          requires_parent_item_consumer? &&
            params[:parent_item_consumer].nil?
        end

        def auto_resolve_parent_item_consumer
          return error_project_must_belong_to_a_group unless top_level_group.is_a?(Group)
          return error_already_inherited_from_group if already_inherited_from_group?
          return software_factory_error if software_factory_error

          existing = top_level_group.ai_catalog_item_consumers.direct.for_item(item).first
          return ServiceResponse.success(payload: { item_consumer: existing }) if existing && !orphan?(existing)

          self.class.new(
            container: top_level_group,
            current_user: current_user,
            params: { item: item, authorization_container: project, kind: :direct }
          ).execute
        end

        # @note A container that already uses the item falls through, so syncs get `:already_configured`
        #   and orphans heal.
        def enables_deleted_item?
          return false unless item.deleted?

          replace_direct_group_consumer_with_inheritance? || container.ai_catalog_item_consumers.for_item(item.id).none?
        end
        strong_memoize_attr :enables_deleted_item?

        def orphan?(consumer)
          (item.flow? || item.third_party_flow?) && consumer.service_account_id.nil?
        end

        def allowed?
          item_type_allowed?(authorization_container) && can_enable_item?
        end

        def can_enable_item?
          Ability.allowed?(current_user, :create_ai_catalog_item_consumer, authorization_container) &&
            Ability.allowed?(current_user, :read_ai_catalog_item, item)
        end

        def authorization_container
          params[:authorization_container] || container
        end

        def item_type_allowed?(auth_container)
          permission = item_type_create_permission
          permission.nil? || Ability.allowed?(current_user, permission, auth_container)
        end

        def item_type_create_permission
          return :create_ai_foundational_flow_item_consumer if item.foundational_flow?
          return if item.foundational_chat_agent?

          ITEM_TYPE_CREATE_PERMISSIONS.fetch(item.item_type.to_sym)
        end

        def validate_authorization_context!
          return if authorization_context.nil?
          return if authorization_context.is_a?(::Ai::Catalog::Flows::SystemProvisioningAuthorization)

          raise ArgumentError, 'Invalid system provisioning authorization context'
        end

        def system_provisioned?
          authorization_context.is_a?(::Ai::Catalog::Flows::SystemProvisioningAuthorization)
        end

        # Do not attribute the automated membership write to an unauthorized initiator.
        def membership_creator
          return if system_provisioned?

          current_user
        end

        def audit_author
          authorization_context&.audit_author || current_user
        end

        def audit_details
          authorization_context&.audit_details
        end

        # Normal calls and no-op retries retain their existing audit behavior.
        def audit_system_provisioned_membership(project_member)
          return unless system_provisioned? && project_member

          ::Gitlab::Audit::Auditor.audit(
            name: 'member_created',
            author: audit_author,
            scope: project_member.source,
            target: project_member.user,
            target_details: project_member.user.name,
            message: 'Membership created for inherited foundational-flow provisioning',
            additional_details: audit_details.merge(add: 'user_access').merge(
              as: project_member.human_access_labeled,
              member_id: project_member.id,
              member_role_id: project_member.member_role_id
            )
          )

          nil
        end

        def error(message, reason: nil)
          ServiceResponse.error(message: Array(message), reason: reason)
        end

        # A Group Owner with every role can still be blocked by a setting, license or flag.
        def error_item_unavailable
          # No GitLab Duo setting makes a factory available, so point to the permission instead.
          return error_no_permissions if item.software_factory?

          container_noun = authorization_container.is_a?(::Group) ? 'group' : 'project'
          error("This agent or flow isn't available for this #{container_noun}. " \
            "Ask a Group Owner to check the GitLab Duo settings in the top-level group.")
        end

        def error_no_permissions(reason: nil)
          error("You don't have permission to enable this agent or flow", reason: reason)
        end

        def error_flow_triggers_not_allowed
          error("Triggers can't be added when turning on an agent or flow directly for a group")
        end

        def error_foundational_flow_not_in_allowlist
          error("Foundational flow is not allowed by the top-level group settings")
        end

        def error_foundational_flow_triggers_not_allowed
          error("You can't create triggers for foundational flows")
        end

        def error_parent_item_consumer_not_passed
          error("Enable this agent or flow in the top-level group first")
        end

        def error_not_project_or_top_level_group
          error('This agent or flow can only be enabled in projects or top-level groups')
        end

        def error_inheritance_feature_disabled
          error('Turning on agents and flows for a group and all its subgroups is not available')
        end

        def error_already_inherited_from_group
          error("This agent or flow is already inherited from the group and can't be enabled separately",
            reason: :already_inherited)
        end

        def error_replace_existing_direct_configurations_not_confirmed
          error('Inheritance replaces the existing group configuration ' \
            'and any project configurations for this item. Confirm the replacement to continue.')
        end

        def error_no_pinned_version_prefix
          if requires_parent_item_consumer?
            error('This agent or flow must be pinned to a version in the top-level group')
          else
            error('Agent or flow has no latest released version to pin to')
          end
        end

        def error_version_not_released
          error('Pinned version must resolve to a released version of the agent or flow')
        end

        # Foundational flow inheritance is handled separately in
        # https://gitlab.com/gitlab-org/gitlab/-/work_items/627525
        def error_foundational_flow_inheritance_not_supported
          error("Foundational flows can't be turned on using group inheritance")
        end

        def error_item_deleted
          error(s_('AICatalog|Item cannot be enabled because it has been deleted'))
        end

        def error_project_must_belong_to_a_group
          error('Project must belong to a group')
        end

        def error_another_software_factory_enabled
          error(s_('AICatalog|Only one Software Factory can be enabled in a project'))
        end

        def error_software_factory_inheritance_not_supported
          error("A Software Factory can't be turned on using group inheritance")
        end
      end
    end
  end
end
