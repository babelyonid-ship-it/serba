# frozen_string_literal: true

module Security
  module ScanProfiles
    # Approximate credits for a whole-repository Business Logic scan, per model.
    # Stays a plain read object: the GraphQL field (read_security_scan_profiles) and the mutation
    # before RunService do the permission checks, not this class.
    class ScanEstimateService
      include ActiveSupport::NumberHelper

      # rubocop:disable Lint/StructNewOverride -- the members mirror the GraphQL fields
      # `project` is the project the estimate is for, the boundary of a granular token.
      Estimate = Struct.new(:project, :state, :min, :max, :typical, :model, :effort, :label, keyword_init: true)
      # rubocop:enable Lint/StructNewOverride

      FEATURE = :bl_security
      GITLAB_PROVIDER = ::Ai::ModelSelection::FeaturesConfigurable::MODEL_PROVIDER
      MEASURED_EFFORT = 'low'
      SELF_HOSTED_MODEL = 'self_hosted'
      # The figures are the recalibrated `low` effort range from https://gitlab.com/gitlab-org/gitlab/-/issues/644759.
      # Model ref (hosting variants append a suffix) => full observed range across the 12 apps and median at low effort.
      ESTIMATES = {
        'claude_sonnet_5_5' => { min: 10, max: 31, typical: 12 }
      }.freeze

      def initialize(project:, user: nil)
        @project = project
        @user = user
      end

      def execute
        model = selected_model_ref
        effort = ::Ai::Catalog::FoundationalFlow::BlSecurity::Context.scan_effort_for(project)

        figures = ESTIMATES.find { |ref, _| model_matches?(model, ref) }&.last
        return not_measured(model, effort) unless figures && effort == MEASURED_EFFORT

        Estimate.new(project: project, state: :range, model: model, effort: effort, **figures, label: format(
          s_('SecurityScanEstimate|About %{min}-%{max} credits for a whole-repository scan at low effort ' \
            '(approximate, not a price)'),
          min: number_to_delimited(figures[:min]), max: number_to_delimited(figures[:max])))
      end

      private

      attr_reader :project, :user

      # @note Hosting variants append a suffix (claude_sonnet_5_5_vertex); claude_sonnet_5_50 is not
      #   claude_sonnet_5_5.
      def model_matches?(model, ref)
        model.to_s == ref || model.to_s.start_with?("#{ref}_")
      end

      def not_measured(model, effort)
        Estimate.new(project: project, state: :not_measured, model: model, effort: effort,
          label: s_('SecurityScanEstimate|Not measured'))
      end

      # @note The model the flow runs, from its own lookup: a self-hosted bl_security model comes first, and a
      #   credit-gated or ineligible pin is dropped, so AI Gateway serves its default. The user stays, so an
      #   unlisted pin is dropped as well, but log: false keeps this read out of the unlisted_pinned_model log.
      def selected_model_ref
        metadata = ::Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService.new(
          feature_name: FEATURE, root_namespace: project.root_ancestor, current_user: user, log: false
        ).execute[::Gitlab::Llm::AiGateway::AgentPlatform::ModelMetadata::HEADER_KEY]
        params = metadata ? ::Gitlab::Json::SafeParser.parse(metadata) : {}
        provider = params['provider'].to_s
        return SELF_HOSTED_MODEL if provider.present? && provider != GITLAB_PROVIDER

        return params['identifier'] if params['identifier'].present?
        return if self_managed_feature_disabled?

        ::Ai::ModelSelection::ModelDefinitions.fetch(user).parser&.default_model_ref_for_feature(FEATURE)
      end

      # @note A disabled bl_security setting stops the flow from starting, so no default model applies.
      def self_managed_feature_disabled?
        !::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions) &&
          ::Ai::FeatureSetting.find_by_feature(FEATURE)&.disabled?
      end
    end
  end
end
