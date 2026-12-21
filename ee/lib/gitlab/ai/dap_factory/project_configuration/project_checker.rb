# frozen_string_literal: true

module Gitlab
  module Ai
    module DapFactory
      class ProjectConfiguration
        # Checks that a project can run a Software Factory: its statuses, the flows it runs, and the review settings.
        class ProjectChecker
          include Gitlab::Utils::StrongMemoize

          def initialize(configuration, project, definition:)
            @configuration = configuration
            @project = project
            @definition = definition
            @errors = []
            @warnings = []
          end

          def check
            check_statuses
            check_flows
            check_review_settings
            warn_chaining_off

            Result.new(configuration: (configuration if errors.empty?), errors: errors.freeze,
              warnings: warnings.freeze)
          end
          strong_memoize_attr :check

          # @note An AI Catalog fallback flow that is off is an error, not a flow to turn on.
          def flows_to_turn_on
            needed_flows.filter_map do |needed|
              reference = foundational_reference(needed.flow)
              reference if reference && enabled_flows.exclude?(needed.flow)
            end.uniq
          end

          private

          attr_reader :configuration, :project, :definition, :errors, :warnings

          def error(path, code, message)
            errors << Message.new(path: path, code: code, message: message)
          end

          def warning(path, code, message)
            warnings << Message.new(path: path, code: code, message: message)
          end

          def check_statuses
            statuses = configuration.stages.select(&:enabled?).map { |stage| ["status.#{stage.key}", stage.status] }
            statuses << ["status.#{PLAN_APPROVED}", configuration.plan_approved_status]

            statuses.each do |path, status|
              next if status.nil? || project_status_names.include?(status)

              error(path, :unknown_status, unknown_status_message(status))
            end
          end

          def unknown_status_message(status)
            match = project_status_names.find { |name| name.casecmp?(status) }
            unless match
              return format(s_('DapSoftwareFactory|"%{status}" is not a work item status in this project.'),
                status: status)
            end

            format(s_('DapSoftwareFactory|"%{status}" is not a work item status in this project. ' \
              'Did you mean "%{match}"?'), status: status, match: match)
          end

          def project_status_names
            project.root_ancestor.statuses.map(&:name)
          end
          strong_memoize_attr :project_status_names

          def needed_flows
            NeededFlows.new(configuration, definition).to_a
          end
          strong_memoize_attr :needed_flows

          def check_flows
            picked, defined = needed_flows.partition(&:picked?)
            custom, foundational = picked.partition(&:custom?)

            foundational.each { |needed| check_picked_foundational_flow(needed) }
            check_custom_flows(custom)
            defined.each { |needed| check_definition_flow(needed) }
          end

          def check_picked_foundational_flow(needed)
            flow = find_foundational_flow(needed.flow)
            unless flow
              return error(needed.path, :unknown_foundational_flow,
                format(s_('DapSoftwareFactory|%{flow} is not a foundational flow. Use the reference of a ' \
                  'foundational flow, such as developer/v1.'), flow: needed.flow))
            end

            check_foundational_flow_available(needed, flow, needed.flow)
            warn_fix_loop_not_applied(needed, needed.flow) if review?(needed)
          end

          def check_definition_flow(needed)
            flow = needed.flow
            foundational = find_foundational_flow(flow.foundational) if flow.foundational
            return check_foundational_flow_available(needed, foundational, flow.foundational) if foundational
            return check_catalog_flow(needed) if flow.catalog_name.present?

            error(needed.path, :unknown_flow,
              format(s_('DapSoftwareFactory|%{flow} is not a foundational flow.'), flow: flow.foundational))
          end

          def check_foundational_flow_available(needed, flow, name)
            return if flow.available_for?(project.root_ancestor)

            message =
              if needed.pickable?
                format(s_('DapSoftwareFactory|%{flow} is not available for this project, so %{stage} cannot run it. ' \
                  'Use another flow.'), flow: name, stage: needed.stage.capitalize)
              else
                format(s_('DapSoftwareFactory|%{flow} is not available for this project.'), flow: name)
              end

            error(needed.path, :foundational_flow_unavailable, message)
          end

          def check_catalog_flow(needed)
            name = needed.flow.catalog_name

            if !project.root_ancestor.duo_custom_flows_enabled
              error(needed.path, :custom_flows_disabled,
                format(s_('DapSoftwareFactory|%{flow} is a custom flow, and custom flows are turned off for this ' \
                  'group.'), flow: name))
            elsif enabled_flows.exclude?(needed.flow)
              error(needed.path, :flow_not_enabled, format(turn_on_in_catalog_message, flow: name))
            end
          end

          def check_custom_flows(custom)
            return if custom.empty?

            items = enabled_flow_items(custom.map(&:flow).uniq)

            custom.each do |needed|
              item = items[needed.flow]
              problem = flow_problem(item)
              next error(needed.path, problem.first, format(problem.last, flow: needed.flow)) if problem

              warn_fix_loop_not_applied(needed, item.foundational_flow_reference) if review?(needed)
            end
          end

          # @note Leaves out custom flows, which `enabled_flow_items` checks.
          def enabled_flows
            flow_resolver.consumer_ids(needed_flows.reject(&:custom?).map(&:flow)).keys.to_set
          end
          strong_memoize_attr :enabled_flows

          def flow_resolver
            ::Ai::DapFactory::FlowResolver.new(project)
          end
          strong_memoize_attr :flow_resolver

          def foundational_reference(flow)
            reference = flow.is_a?(Definition::Flow) ? flow.foundational : flow
            return unless reference.is_a?(String)

            find_foundational_flow(reference)&.foundational_flow_reference
          end

          def find_foundational_flow(reference)
            ::Ai::Catalog::FoundationalFlow.find_by_reference(reference) # rubocop:disable Gitlab/Ai/AvoidFoundationalFlowStringLookup -- the reference comes from the file or the definition
          end

          # @note Returns only items enabled in the project and not blocked by its settings, so a missing, private,
          #   not enabled or blocked item gives one answer and the file cannot probe which items exist.
          def enabled_flow_items(ids)
            items = ::Ai::Catalog::Item.not_deleted.id_in(ids).index_by(&:id)
            consumers = ::Ai::Catalog::ItemConsumer.for_projects(project).by_enabled(true).for_item(items.keys)
              .limit(items.size).to_a
            ::Ai::Catalog::Preloaders::ItemConsumerPolicyPreloader.new(consumers).execute
            enabled_ids = consumers.reject do |consumer|
              consumer.blocked_by_settings_for?(project) || consumer.third_party_flow_blocked_for?(project) ||
                consumer.beta_flow_blocked_for?(project)
            end.map(&:ai_catalog_item_id)

            items.slice(*enabled_ids)
          end

          def flow_problem(item)
            return [:flow_not_enabled, flow_not_enabled_message] unless item
            return if item.flow? || item.third_party_flow?

            [:not_a_flow, s_('DapSoftwareFactory|%{flow} is turned on in this project, but it is not a flow.')]
          end

          def flow_not_enabled_message
            if ::Feature.enabled?(:ai_catalog_group_inherited_consumers, project.root_ancestor)
              s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in this project, and check ' \
                'that the AI Catalog settings of the top-level group allow it. Flows that are on based on group ' \
                'inheritance cannot be used in a stage.')
            else
              turn_on_in_catalog_message
            end
          end

          def turn_on_in_catalog_message
            s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in the AI Catalog, and check that ' \
              'the AI Catalog settings of the top-level group allow it.')
          end

          def warn_fix_loop_not_applied(needed, reference)
            return if reference == ::Ai::FlowTriggers::FixLoop.developer_reference

            warning(needed.path, :fix_loop_not_applied,
              format(s_('DapSoftwareFactory|%{flow} is not GitLab Duo Developer, so the fix loop does not apply. ' \
                'The flow runs on every request for changes, and `stages.review.max_fix_runs` does not limit it.'),
                flow: needed.flow))
          end

          # @note The product does not turn these settings on, and without them the Review stage never starts.
          def check_review_settings
            return unless configuration.stage('review').runs_flow?

            definition.requires['project_settings'].each do |name|
              setting = auto_review.setting(name)
              next if setting.enabled

              review_setting_error(name, setting)
            end
          end

          def review_setting_error(name, setting)
            if !setting.available
              error('stages.review', :setting_unavailable,
                format(s_('DapSoftwareFactory|%{setting} is not available for this project.'), setting: name))
            elsif setting.locked
              error('stages.review', :setting_locked,
                format(s_("DapSoftwareFactory|%{setting} is turned off and locked by the group, so it can't be " \
                  "turned on."), setting: name))
            else
              error('stages.review', :setting_off,
                format(s_('DapSoftwareFactory|Turn on %{setting} in the project settings so the Review stage ' \
                  'starts.'), setting: name))
            end
          end

          def auto_review
            ::Ai::DapFactory::AutoReview.new(project)
          end
          strong_memoize_attr :auto_review

          def warn_chaining_off
            return if ::Feature.enabled?(:ai_flow_trigger_chaining, project.root_ancestor)

            configuration.stages.select { |stage| stage.runs_flow? && !stage.checkpoint? }.each do |stage|
              warning("stages.#{stage.key}", :chaining_off,
                s_('DapSoftwareFactory|Flow chaining is off for this group, so the work item does not move to the ' \
                  'next status when the flow finishes.'))
            end

            return unless configuration.stage('review').runs_flow?

            warning('stages.review', :chaining_off,
              s_('DapSoftwareFactory|Flow chaining is off for this group, so a request for changes by ' \
                'GitLab Duo Code Review starts no fix run.'))
          end

          def review?(needed)
            needed.stage == 'review'
          end
        end
      end
    end
  end
end
