# frozen_string_literal: true

module API
  module Ci
    module Helpers
      module PipelinesHelpers
        extend ActiveSupport::Concern
        extend Grape::API::Helpers

        TEST_REPORT_CACHE_EXPIRY = 2.minutes
        TEST_REPORT_SETTLED_CACHE_EXPIRY = 1.hour
        MAX_TEST_REPORT_BYTES = 250.megabytes
        MAX_TEST_REPORT_TEST_CASES = 250_000

        params :optional_scope do
          optional :scope, types: [String, Array[String]],
            desc: 'Scope of jobs to show. Accepts a single job status or an array of job statuses. If omitted, ' \
              'returns all jobs.',
            values: ::CommitStatus::AVAILABLE_STATUSES,
            coerce_with: ->(scope) {
                           case scope
                           when String
                             [scope]
                           when ::Array
                             scope
                           else
                             ['unknown']
                           end
                         },
            documentation: { example: %w[pending running] }
        end

        params :create_pipeline_params do
          requires :ref, type: String,
            desc: 'Branch or tag to run the pipeline on. For merge request pipelines, use the merge request ' \
              'pipelines endpoint.',
            documentation: { example: 'develop' }
          optional :variables, type: Array, object_elements: true,
            desc: 'Array of variables to make available in the pipeline. Each variable is a hash with `key`, ' \
              '`value`, and `variable_type`. If `variable_type` is omitted, it defaults to `env_var`.' do
            optional :key, type: String, desc: 'Key of the variable.', documentation: { example: 'UPLOAD_TO_S3' }
            optional :value, type: String, desc: 'Value of the variable.', documentation: { example: 'true' }
            optional :variable_type, type: String,
              values: ::Ci::PipelineVariable.variable_types.keys, default: 'env_var',
              desc: 'Type of the variable.'
          end
          optional :inputs, type: Hash, desc: 'Map of inputs, as key-value pairs, to use when creating the pipeline. ' \
                                          '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/519958) in ' \
                                          'GitLab 17.10. [Generally ' \
                                          'available](https://gitlab.com/gitlab-org/gitlab/-/issues/536548) in ' \
                                          'GitLab 18.1. Feature flag `ci_inputs_for_pipelines` removed.'
        end

        def test_report_cache_key_and_expiry
          version = test_report_settled_version
          return [[user_project, pipeline, current_user&.id], TEST_REPORT_CACHE_EXPIRY] unless version

          # Not keyed on the project record: its updated_at moves with project activity.
          # full_path is in the key because the report holds project URLs.
          key = [:pipeline_test_report, user_project.full_path, pipeline.id, current_user.id, version]

          [key, TEST_REPORT_SETTLED_CACHE_EXPIRY]
        end

        def test_report_settled_version
          # Anonymous callers share one entry. An agent acting for the user has the user's ID
          # but narrower access, so it must not get an entry rendered for the user.
          return if current_user.nil? || current_user.composite_identity_enforced?
          return unless pipeline.complete? && pipeline.has_test_reports?

          # A job that runs again moves a pipeline in the hierarchy out of a completed status.
          pipelines = pipeline.self_and_project_descendants.select(:status, :updated_at).to_a
          return unless pipelines.all?(&:complete?)

          pipelines.filter_map(&:updated_at).max&.utc&.to_fs(:usec)
        end

        def check_test_report_size!
          return unless ::Gitlab.com? # rubocop:disable Gitlab/AvoidGitlabInstanceChecks -- sized for GitLab.com, like Ci::Build#max_test_cases_per_report
          return unless pipeline.has_test_reports?

          totals = pipeline.accessible_test_report_stored_totals(current_user)

          # Pushed before the reports are read, so a request that times out still logs them.
          ::Gitlab::ApplicationContext.push(
            test_report_decompressed_size: totals[:decompressed_size],
            test_report_test_cases: totals[:test_cases]
          )

          return unless Feature.enabled?(:limit_pipeline_test_report_api_size, user_project)

          over_limit = totals[:decompressed_size] > MAX_TEST_REPORT_BYTES ||
            totals[:test_cases] > MAX_TEST_REPORT_TEST_CASES
          return unless over_limit

          file_too_large!(
            "413 Test report is too large: the test reports of the jobs in this pipeline are larger than " \
              "#{MAX_TEST_REPORT_BYTES / 1.megabyte} MB uncompressed or have more than " \
              "#{MAX_TEST_REPORT_TEST_CASES.to_fs(:delimited)} test cases. " \
              "Use the test report summary endpoint instead."
          )
        end
      end
    end
  end
end

API::Ci::Helpers::PipelinesHelpers.prepend_mod
