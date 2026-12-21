# frozen_string_literal: true

module EE
  module Gitlab
    module Ci
      # This is named ConfigEE to avoid collisions with the
      # EE::Gitlab::Ci::Config namespace
      module ConfigEE
        extend ::Gitlab::Utils::Override

        override :initialize
        def initialize(config, scan_profile_context: nil, **args)
          @scan_profile_context = scan_profile_context
          super(config, **args)
        end

        private

        attr_reader :scan_profile_context

        override :rescue_errors
        def rescue_errors
          [
            *super,
            ::Gitlab::Ci::Config::Required::Processor::RequiredError
          ]
        end

        override :build_config
        def build_config(config, inputs)
          super
            .then { |config| process_required_includes(config) }
            .then { |config| enforce_pipeline_execution_policy_stages(config) }
            .then { |config| process_security_orchestration_policy_includes(config) }
            .then { |config| process_security_scan_profiles_includes(config) }
            .then { |config| wrap_dependency_firewall_job_proxy(config) }
            .then { |config| wrap_dependency_firewall_cache_check(config) }
        end

        def process_required_includes(config)
          return config unless required_pipelines_enabled?

          ::Gitlab::Ci::Config::Required::Processor.new(config).perform
        end

        def enforce_pipeline_execution_policy_stages(config)
          policy_context = pipeline_policy_context&.pipeline_execution_context
          return config if policy_context.nil?

          logger.instrument(:config_pipeline_execution_policy_stages_inject, once: true) do
            policy_context.enforce_stages!(config: config)
          end
        rescue ::Gitlab::Ci::Config::StagesMerger::InvalidStageConditionError => e
          raise ::Gitlab::Ci::Config::ConfigError, e.message
        end

        def process_security_orchestration_policy_includes(config)
          return config if skip_policy_scan_injection?

          logger.instrument(:config_scan_execution_policy_processor, once: true) do
            ::Gitlab::Ci::Config::SecurityOrchestrationPolicies::Processor.new(config, context, source_ref_path,
              pipeline_policy_context).perform
          end
        end

        def process_security_scan_profiles_includes(config)
          return config if skip_policy_scan_injection?

          ::Gitlab::Ci::Config::SecurityScanProfiles::Processor.new(config, context, source_ref_path, source).perform
        end

        # After scan execution policies and scan profiles, so their jobs are wrapped too.
        def wrap_dependency_firewall_job_proxy(config)
          # Check the flag first, so projects not using the firewall skip the whole path.
          return config unless dependency_firewall_native_enablement_proxy_enabled?

          scripts = pipeline_policy_context&.dependency_firewall_job_proxy_scripts
          return config unless scripts

          ::Gitlab::Ci::Config::DependencyFirewall::JobProxyProcessor.new(config, **scripts).perform
        end

        # Last of all, so its before_script runs first: the check is done before the job proxy starts, so it
        # never runs behind the proxy, whether or not the proxy is injected.
        def wrap_dependency_firewall_cache_check(config)
          # Its own flag, checked first so projects not using the check skip the whole path.
          return config unless dependency_firewall_cache_check_injection_enabled?

          scripts = pipeline_policy_context&.dependency_firewall_job_scripts(
            ::Security::DependencyFirewall::CacheCheck::Builder
          )
          return config unless scripts

          ::Security::DependencyFirewall::CacheCheck::Processor.new(config, **scripts).perform
        end

        # rubocop:disable Gitlab/ModuleWithInstanceVariables -- mirrors required_pipelines_enabled?
        def dependency_firewall_native_enablement_proxy_enabled?
          @project.present? && ::Feature.enabled?(:dependency_firewall_native_enablement_proxy, @project)
        end

        def dependency_firewall_cache_check_injection_enabled?
          @project.present? && ::Feature.enabled?(:dependency_firewall_cache_check_injection, @project)
        end
        # rubocop:enable Gitlab/ModuleWithInstanceVariables

        # We need to prevent policy scans (SEP jobs and security scan profile
        # jobs) from being injected into PEP pipelines because they need to be
        # added only into the main pipeline. This applies both to policy
        # pipelines built during PEP creation and to scheduled PEP pipelines.
        def skip_policy_scan_injection?
          policy_context = pipeline_policy_context&.pipeline_execution_context
          return false if policy_context.nil?

          policy_context.creating_any_policy_pipeline?
        end

        def required_pipelines_enabled?
          @project.present? && ::Feature.enabled?(:required_pipelines, @project) # rubocop:disable Gitlab/ModuleWithInstanceVariables -- temporary usage
        end

        override :build_context
        def build_context(**args)
          super.tap do |context|
            context.scan_profile_context = scan_profile_context
          end
        end
      end
    end
  end
end
