# frozen_string_literal: true

module API
  module Admin
    class PlanLimits < ::API::Base
      before { authenticated_as_admin! }

      PLAN_LIMITS_TAGS = %w[plan_limits].freeze
      feature_category :plan_provisioning

      helpers do
        def current_plan(name)
          plan = ::GitlabSubscriptions::SystemDefined::Plan.find_by(name: name) # rubocop:disable CodeReuse/ActiveRecord -- fixed items model, no query

          not_found!('Plan') unless ::GitlabSubscriptions::SystemDefined::Plan.instance_plans.include?(plan)
          plan
        end
      end

      desc 'Get current plan limits' do
        detail 'List the current limits of a plan on the GitLab instance.'
        success Entities::PlanLimit
        failure [
          { code: 401, message: 'Unauthorized' },
          { code: 403, message: 'Forbidden' }
        ]
        tags PLAN_LIMITS_TAGS
      end
      params do
        optional :plan_name, type: String, values: ::GitlabSubscriptions::SystemDefined::Plan.all_plans,
          default: ::GitlabSubscriptions::SystemDefined::Plan::DEFAULT,
          desc: 'Name of the plan to get the limits from.'
      end
      route_setting :authorization, permissions: :read_plan_limit, boundary_type: :instance, assignable_when: [:admin]
      get "application/plan_limits" do
        params = declared_params(include_missing: false)
        plan = current_plan(params.delete(:plan_name))

        present plan.actual_limits, with: Entities::PlanLimit
      end

      desc 'Change plan limits' do
        detail 'Modify the limits of a plan on the GitLab instance.'
        success Entities::PlanLimit
        failure [
          { code: 400, message: 'Bad request' },
          { code: 401, message: 'Unauthorized' },
          { code: 403, message: 'Forbidden' }
        ]
        tags PLAN_LIMITS_TAGS
      end
      params do
        requires :plan_name, type: String, values: ::GitlabSubscriptions::SystemDefined::Plan.all_plans,
          desc: 'Name of the plan to update.'

        optional :ai_project_memories_per_user, type: Integer,
          desc: 'Maximum number of project memory entries one user can keep in a project. ' \
            'Set to `0` for unlimited. GitLab does not enforce this limit yet. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/280720) in GitLab 19.8.'
        optional :cargo_max_file_size, type: Integer,
          desc: 'Maximum Cargo package file size in bytes. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/33060) in GitLab 19.3.'
        optional :ci_instance_level_variables, type: Integer,
          desc: 'Maximum number of instance-level CI/CD variables that can be defined.'
        optional :ci_pipeline_inputs_count, type: Integer, values: 0..::PlanLimits::MAX_CI_PIPELINE_INPUTS,
          desc: 'Maximum number of CI/CD inputs in a single pipeline. Set to `0` to block all CI/CD inputs. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/601218) in GitLab 19.7.'
        optional :ci_pipeline_size, type: Integer, desc: 'Maximum number of jobs in a single pipeline.'
        optional :ci_pipeline_variables_count, type: Integer,
          desc: 'Maximum number of pipeline variables in a single pipeline. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253433) in GitLab 19.6.'
        optional :ci_variable_value_size, type: Integer,
          desc: 'Maximum size of a CI/CD variable value in bytes. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253433) in GitLab 19.6.'
        optional :ci_variable_file_value_size, type: Integer,
          desc: 'Maximum size of a file type CI/CD variable value in bytes. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253433) in GitLab 19.6.'
        optional :ci_active_jobs, type: Integer, desc: 'Total number of jobs in currently active pipelines.'
        optional :ci_project_subscriptions, type: Integer,
          desc: 'Maximum number of pipeline subscriptions to and from a project.'
        optional :ci_pipeline_schedules, type: Integer, desc: 'Maximum number of pipeline schedules.'
        optional :ci_needs_size_limit, type: Integer, desc: 'Maximum number of `needs` dependencies that a job can ' \
                                                        'have.'
        optional :ci_job_variables_count, type: Integer,
          desc: 'Maximum number of job variables in a single job. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/254701) in GitLab 19.6.'
        optional :ci_project_variables_count, type: Integer,
          desc: 'Maximum number of CI/CD variables in a project. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/613420) in GitLab 19.7.'
        optional :ci_group_variables_count, type: Integer,
          desc: 'Maximum number of CI/CD variables in a group. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/613419) in GitLab 19.7.'
        optional :ci_pipeline_schedule_variables_count, type: Integer,
          desc: 'Maximum number of variables in a single pipeline schedule. Default is `0`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267557) in GitLab 19.7.'
        optional :ci_registered_group_runners, type: Integer,
          desc: 'Maximum number of runners created or active in a group during the past seven days.'
        optional :ci_registered_project_runners, type: Integer,
          desc: 'Maximum number of runners created or active in a project during the past seven days.'
        optional :conan_max_file_size, type: Integer, desc: 'Maximum Conan package file size in bytes.'
        optional :dap_concurrent_sessions, type: Integer,
          desc: 'Maximum number of active GitLab Duo Agent Platform sessions per top-level namespace. ' \
            'Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/281067) in GitLab 19.8. ' \
            'This parameter is in beta and might be changed or removed without notice.'
        optional :dotenv_size, type: Integer,
          desc: 'Maximum size of a dotenv artifact in bytes. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/432529) in GitLab 17.1.'
        optional :dotenv_variables, type: Integer,
          desc: 'Maximum number of variables in a dotenv artifact. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/432529) in GitLab 17.1.'
        optional :draft_notes_per_merge_request, type: Integer,
          desc: 'Maximum number of draft notes one user can have on a merge request. Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267480) in GitLab 19.6.'
        optional :enforcement_limit, type: Integer,
          desc: 'Maximum storage size for root namespace limit enforcement, in MiB.'
        optional :generic_packages_max_file_size, type: Integer, desc: 'Maximum generic package file size in bytes.'
        optional :git_egress_bytes_per_month, type: Integer,
          desc: 'Maximum number of bytes a top-level group or personal namespace can fetch through Gitway ' \
            'each month. Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/645014) in GitLab 19.7.'
        optional :git_egress_limit_mode, type: String, values: ::PlanLimits.git_egress_limit_modes.keys,
          desc: 'What Gitway does with Git requests for a namespace that has reached ' \
            '`git_egress_bytes_per_month` this month. `log`, the default, allows them and logs them. ' \
            '`throttle` allows them and slows down clones and fetches over HTTPS and SSH at a rate configured in ' \
            'Gitway. `hard` refuses them. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/645014) in GitLab 19.7. ' \
            '`throttle` mode [added](https://gitlab.com/gitlab-org/gitlab/-/work_items/648167) in GitLab 19.8.'
        optional :helm_max_file_size, type: Integer, desc: 'Maximum Helm chart file size in bytes.'
        optional :maven_max_file_size, type: Integer, desc: 'Maximum Maven package file size in bytes.'
        optional :notification_limit, type: Integer,
          desc: 'Maximum storage size for root namespace limit notifications, in MiB.'
        optional :npm_max_file_size, type: Integer, desc: 'Maximum npm package file size in bytes.'
        optional :nuget_max_file_size, type: Integer, desc: 'Maximum NuGet package file size in bytes.'
        optional :organization_hooks, type: Integer,
          desc: 'Maximum number of system hooks per organization, for hooks managed by organization ' \
            'administrators. Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/work_items/632599) in GitLab 19.6.'
        optional :pypi_max_file_size, type: Integer, desc: 'Maximum PyPI package file size in bytes.'
        optional :service_desk_outbound_emails_per_hour, type: Integer,
          desc: 'Maximum number of outbound Service Desk emails per hour, per top-level namespace. Set to `0` for ' \
            'unlimited. [Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253087) in GitLab ' \
            '19.4.'
        optional :service_desk_outbound_emails_per_day, type: Integer,
          desc: 'Maximum number of outbound Service Desk emails per day, per top-level namespace. Set to `0` for ' \
            'unlimited. [Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253087) in GitLab ' \
            '19.4.'
        optional :swift_max_file_size, type: Integer,
          desc: 'Maximum Swift package file size in bytes. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/12233) in GitLab 19.6.'
        optional :terraform_module_max_file_size, type: Integer,
          desc: 'Maximum Terraform module package file size in bytes.'
        optional :storage_size_limit, type: Integer, desc: 'Maximum storage size for the root namespace, in MiB.'
        optional :pipeline_hierarchy_size, type: Integer,
          desc: "Maximum number of downstream pipelines in a pipeline's hierarchy tree. The default is `1000`. " \
            "Higher values are not recommended."
        optional :web_hook_calls, type: Integer,
          desc: 'Maximum number of times a webhook can be called per minute, per top-level namespace. Set to `0` for ' \
            'unlimited. [Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/571738) in GitLab 18.5.'
        optional :web_hook_calls_low, type: Integer,
          desc: 'Maximum number of times a webhook can be called per minute, per top-level namespace. Set to `0` for ' \
            'unlimited. GitLab.com only.'
        optional :web_hook_calls_mid, type: Integer,
          desc: 'Maximum number of times a webhook can be called per minute, per top-level namespace. Set to `0` for ' \
            'unlimited. GitLab.com only.'
        optional :integration_executions, type: Integer,
          desc: 'Maximum number of integration executions that can be enqueued per minute, per top-level ' \
            'namespace, excluding Datadog. Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/266721) in GitLab 19.6. ' \
            'This parameter is in beta and might be changed or removed without notice.'
        optional :integration_executions_datadog, type: Integer,
          desc: 'Maximum number of Datadog integration executions that can be enqueued per minute, per ' \
            'top-level namespace. Set to `0` for unlimited. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/266721) in GitLab 19.6. ' \
            'This parameter is in beta and might be changed or removed without notice.'
        optional :max_pipelines_per_merge_train, type: Integer,
          desc: 'Maximum number of parallel pipelines per merge train. The default is `20` and the minimum is `1`. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/374188) in GitLab 19.0.'
      end
      route_setting :authorization, permissions: :update_plan_limit, boundary_type: :instance, assignable_when: [:admin]
      put "application/plan_limits" do
        params = declared_params(include_missing: false)
        plan = current_plan(params.delete(:plan_name))

        result = ::Admin::PlanLimits::UpdateService.new(params, current_user: current_user, plan: plan).execute

        if result[:status] == :success
          present plan.actual_limits, with: Entities::PlanLimit
        else
          render_validation_error!(plan.actual_limits)
        end
      end
    end
  end
end
