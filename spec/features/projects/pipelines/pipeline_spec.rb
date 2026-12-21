# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Pipeline', :js, feature_category: :continuous_integration do
  include ProjectForksHelper

  let_it_be(:project, freeze: false) { create(:project) }

  let_it_be_with_reload(:user) { create(:user) }
  let(:role) { :developer }

  before do
    sign_in(user)
    project.add_role(user, role)
  end

  shared_context 'pipeline builds' do
    let!(:external_stage) { create(:ci_stage, name: 'external', pipeline: pipeline) }
    let(:build_stage) { create(:ci_stage, name: 'build', position: 0, pipeline: pipeline) }
    let(:test_stage) { create(:ci_stage, name: 'test', position: 1, pipeline: pipeline) }
    let(:deploy_stage) { create(:ci_stage, name: 'deploy', position: 2, pipeline: pipeline) }

    let!(:build_passed) do
      create(:ci_build, :success, pipeline: pipeline, ci_stage: build_stage, name: 'build-job')
    end

    let!(:build_failed) do
      create(:ci_build, :failed, pipeline: pipeline, ci_stage: test_stage, name: 'test-job')
    end

    let!(:build_preparing) do
      create(:ci_build, :preparing, pipeline: pipeline, ci_stage: deploy_stage, name: 'prepare-job')
    end

    let!(:build_running) do
      create(:ci_build, :running, pipeline: pipeline, ci_stage: deploy_stage, name: 'deploy-job')
    end

    let!(:build_manual) do
      create(:ci_build, :manual, pipeline: pipeline, ci_stage: deploy_stage, name: 'manual-job')
    end

    let!(:build_scheduled) do
      create(:ci_build, :scheduled, pipeline: pipeline, ci_stage: deploy_stage, name: 'delayed-job')
    end

    let!(:build_external) do
      create(
        :generic_commit_status,
        status: 'success',
        pipeline: pipeline,
        name: 'jenkins-job',
        ci_stage: external_stage,
        ref: 'master',
        target_url: 'http://gitlab.com/status'
      )
    end
  end

  describe 'GET /:project/-/pipelines/:id' do
    include_context 'pipeline builds'

    let_it_be(:group) { create(:group) }
    let_it_be_with_reload(:project) { create(:project, :repository, group: group) }

    let(:pipeline) do
      create(:ci_pipeline, name: 'Build pipeline', project: project, ref: 'master', sha: project.commit.id, user: user)
    end

    subject(:visit_pipeline) { visit project_pipeline_path(project, pipeline) }

    context 'page tabs' do
      before do
        visit_pipeline
      end

      context 'without permission to access builds' do
        let_it_be(:project) { create(:project, :public, :repository, public_builds: false) }
        let(:role) { :guest }

        it 'does not show the pipeline details page' do
          expect(page).to have_content('Page not found')
        end
      end
    end

    context 'when the pipeline status changes' do
      include Spec::Support::Helpers::GraphqlSubscriptionHelpers

      let(:header_status) { '[data-testid="pipeline-header"] [data-testid="ci-icon"]' }

      before do
        pipeline.update!(status: :running)
      end

      it 'updates the header status from the subscription' do
        wait_for_new_graphql_subscription('pipelineHeaderStatusUpdatedSubscription') { visit_pipeline }

        expect(page).to have_css(header_status, text: 'Running')

        pipeline.update!(status: :success)
        GraphqlTriggers.ci_pipeline_status_updated(pipeline)

        expect(page).to have_css(header_status, text: 'Passed')
      end
    end

    context 'when a manual job cannot be run' do
      let(:outdated_deployment_message) { 'A newer deployment has already run.' }

      let!(:outdated_deploy) do
        create(:ci_build, :manual, :deploy_job, :with_deployment,
          pipeline: pipeline, ci_stage: deploy_stage, name: 'outdated-deploy', environment: 'production')
      end

      before do
        create(:deployment, :success, project: project, environment: outdated_deploy.deployment.environment,
          sha: project.repository.commit('master~1').sha)

        visit_pipeline
      end

      it 'names the outdated deployment on the disabled play button' do
        within('#ci-badge-outdated-deploy') do
          expect(page).to have_button(outdated_deployment_message, disabled: true)
        end
      end

      context 'when the user is not allowed to run manual jobs' do
        # A Reporter without a namespace breaks the page, which calls namespace.find_fork_of.
        let(:user) { create(:user, :with_namespace) }
        let(:role) { :reporter }

        it 'keeps the permission message for a job without an outdated deployment' do
          within('#ci-badge-manual-job') do
            expect(page).to have_button('You are not authorized to run this manual job', disabled: true)
          end
        end

        it 'still names the outdated deployment, which blocks every user' do
          within('#ci-badge-outdated-deploy') do
            expect(page).to have_button(outdated_deployment_message, disabled: true)
          end
        end
      end
    end

    describe 'test tabs' do
      before do
        visit_pipeline
      end

      context 'without test reports' do
        let(:pipeline) { create(:ci_pipeline, project: project) }

        it 'shows zero' do
          expect(page).to have_testid('tests-counter', text: '0', exact_text: true, visible: :all)
        end
      end
    end

    context 'when deleting' do
      let(:role) { :owner }

      before do
        # Deleting cancels the running jobs, and the resulting status push can race the
        # poll that sees the deleted pipeline, logging Apollo "Missing field" console errors.
        allow(GraphqlTriggers).to receive(:ci_pipeline_status_updated)

        visit_pipeline

        click_button 'Delete'
        click_button 'Delete pipeline'
      end

      it 'redirects to pipeline overview page', :sidekiq_inline do
        expect(page).to have_content('The pipeline has been deleted')
        expect(page).to have_current_path(project_pipelines_path(project), ignore_query: true)
      end
    end

    context 'when pipeline is detached merge request pipeline' do
      let(:source_project) { project }
      let(:target_project) { project }

      let(:merge_request) do
        create(
          :merge_request,
          :with_detached_merge_request_pipeline,
          source_project: source_project,
          target_project: target_project
        )
      end

      let(:pipeline) do
        merge_request.all_pipelines.last
      end

      context 'when source project is a forked project' do
        let(:source_project) { fork_project(project, user, repository: true) }

        before do
          visit project_pipeline_path(source_project, pipeline)
        end

        it 'shows the pipeline information', :sidekiq_might_not_need_inline do
          within_testid 'pipeline-header' do
            expect(page).to have_content("#{pipeline.statuses.count} jobs")
            expect(page).to have_content("Related merge request !#{merge_request.iid} " \
                                         "to merge #{merge_request.source_branch}")
            expect(page).to have_link("!#{merge_request.iid}",
              href: project_merge_request_path(project, merge_request))
            expect(page).to have_link(merge_request.source_branch,
              href: project_commits_path(merge_request.source_project, merge_request.source_branch))
          end
        end
      end
    end

    context 'when pipeline is merge request pipeline' do
      let(:project) { create(:project, :repository, group: group) }
      let(:source_project) { project }
      let(:target_project) { project }

      let(:merge_request) do
        create(:merge_request,
          :with_merge_request_pipeline,
          source_project: source_project,
          target_project: target_project,
          merge_sha: project.commit.id)
      end

      let(:pipeline) do
        merge_request.all_pipelines.last
      end

      before do
        pipeline.update!(user: user)
      end

      context 'when source project is a forked project' do
        let(:source_project) { fork_project(project, user, repository: true) }

        before do
          visit project_pipeline_path(source_project, pipeline)
        end

        it 'shows the pipeline information', :sidekiq_might_not_need_inline do
          within_testid 'pipeline-header' do
            expect(page).to have_content("#{pipeline.statuses.count} jobs")
            expect(page).to have_content("Related merge request !#{merge_request.iid} " \
                                       "to merge #{merge_request.source_branch} " \
                                       "into #{merge_request.target_branch}")
            expect(page).to have_link("!#{merge_request.iid}",
              href: project_merge_request_path(project, merge_request))
            expect(page).to have_link(merge_request.source_branch,
              href: project_commits_path(merge_request.source_project, merge_request.source_branch))
            expect(page).to have_link(merge_request.target_branch,
              href: project_commits_path(merge_request.target_project, merge_request.target_branch))
          end
        end
      end
    end
  end

  context 'when user does not have access to read jobs' do
    before do
      project.update!(public_builds: false)
    end

    describe 'GET /:project/-/pipelines/:id' do
      include_context 'pipeline builds'

      let_it_be(:project, freeze: false) { create(:project, :repository) }

      let(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', sha: project.commit.id, user: user) }

      before do
        visit project_pipeline_path(project, pipeline)
      end

      it 'shows the pipeline graph and links to jobs', :aggregate_failures do
        expect(page).to have_css('.js-pipeline-graph')
        expect(page).to have_content('build')
        expect(page).to have_content('test')
        expect(page).to have_content('deploy')
        expect(page).to have_content('Retry')
        expect(page).to have_button('Cancel the running pipeline')
        expect(page).to have_css('[data-testid="ci-job-item"]')
      end
    end
  end

  context 'when a bridge job exists' do
    include_context 'pipeline builds'

    let_it_be(:project) { create(:project, :repository) }
    let_it_be(:downstream) { create(:project, :repository) }

    let(:pipeline) do
      create(
        :ci_pipeline,
        project: project,
        ref: 'master',
        sha: project.commit.id,
        user: user
      )
    end

    let!(:bridge) do
      create(
        :ci_bridge,
        pipeline: pipeline,
        name: 'cross-build',
        user: user,
        downstream: downstream
      )
    end

    describe 'GET /:project/-/pipelines/:id' do
      context 'when a scheduled pipeline is created by a blocked user', :sidekiq_inline do
        let(:project)  { create(:project, :repository) }

        let(:schedule) do
          create(:ci_pipeline_schedule,
            project: project,
            owner: project.first_owner,
            description: 'blocked user schedule'
          ).tap do |schedule|
            schedule.update_column(:next_run_at, 1.minute.ago)
          end
        end

        before do
          schedule.owner.block!
          PipelineScheduleWorker.new.perform
        end

        it 'displays the PipelineSchedule in an inactive state' do
          visit project_pipeline_schedules_path(project)
          click_link('Inactive')

          expect(page).to have_css('[data-testid="pipeline-schedule-description"]', text: 'blocked user schedule')
        end

        it 'does not create a new Pipeline' do
          visit project_pipelines_path(project)

          # Only the push pipeline from the 'pipeline builds' context is listed
          expect(page).to have_css('[data-testid="pipeline-table-row"]', count: 1)
          expect(page).to have_no_css('[data-testid="pipeline-url-scheduled"]')
          expect(schedule.last_pipeline).to be_nil
        end
      end
    end

    describe 'GET /:project/-/pipelines/:id/builds' do
      before do
        visit builds_project_pipeline_path(project, pipeline)
      end

      it 'shows a bridge job on a list' do
        expect(page).to have_content('cross-build')
        expect(page).to have_content(bridge.id)
      end
    end
  end

  context 'when build requires resource', :sidekiq_inline do
    let_it_be(:project, freeze: false) { create(:project, :repository) }

    let(:pipeline) { create(:ci_pipeline, project: project) }
    let(:resource_group) { create(:ci_resource_group, project: project) }
    let(:test_stage) { create(:ci_stage, pipeline: pipeline, project: project, name: 'test', position: 1) }
    let(:deploy_stage) { create(:ci_stage, pipeline: pipeline, project: project, name: 'deploy', position: 2) }

    let!(:test_job) do
      create(:ci_build, :pending, name: 'test', ci_stage: test_stage, pipeline: pipeline, project: project)
    end

    let!(:deploy_job) do
      create(
        :ci_build,
        :created,
        ci_stage: deploy_stage,
        name: 'deploy',
        pipeline: pipeline,
        project: project,
        resource_group: resource_group
      )
    end

    describe 'GET /:project/-/pipelines/:id' do
      subject { visit project_pipeline_path(project, pipeline) }

      it 'shows deploy job as created' do
        subject

        within_testid('pipeline-header') do
          expect(page).to have_css('[data-testid="ci-icon"]', text: 'Pending')
        end

        within('.js-pipeline-graph') do
          within(first('[data-testid="stage-column"]')) do
            expect(page).to have_content('test')
            expect(page).to have_css('[data-testid="status_pending_borderless-icon"]')
          end

          within(all('[data-testid="stage-column"]')[1]) do
            expect(page).to have_content('deploy')
            expect(page).to have_css('[data-testid="status_created_borderless-icon"]')
          end
        end
      end

      context 'when test job succeeded' do
        before do
          test_job.success!
        end

        it 'shows deploy job as pending' do
          subject

          within_testid('pipeline-header') do
            expect(page).to have_css('[data-testid="ci-icon"]', text: 'Running')
          end

          within('.js-pipeline-graph') do
            within(first('[data-testid="stage-column"]')) do
              expect(page).to have_content('test')
              expect(page).to have_css('[data-testid="status_success_borderless-icon"]')
            end

            within(all('[data-testid="stage-column"]')[1]) do
              expect(page).to have_content('deploy')
              expect(page).to have_css('[data-testid="status_pending_borderless-icon"]')
            end
          end
        end
      end

      context 'when test job succeeded but there are no available resources' do
        let(:another_job) { create(:ci_build, :running, project: project, resource_group: resource_group) }

        before do
          resource_group.assign_resource_to(another_job)
          test_job.success!
        end

        it 'shows deploy job as waiting for resource' do
          subject

          within_testid('pipeline-header') do
            expect(page).to have_css('[data-testid="ci-icon"]', text: 'Waiting')
          end

          within('.js-pipeline-graph') do
            within(all('[data-testid="stage-column"]')[1]) do
              expect(page).to have_content('deploy')
              expect(page).to have_css('[data-testid="status_pending_borderless-icon"]')
            end
          end
        end

        context 'when resource is released from another job' do
          before do
            another_job.success!
          end

          it 'shows deploy job as pending' do
            subject

            within_testid('pipeline-header') do
              expect(page).to have_css('[data-testid="ci-icon"]', text: 'Running')
            end

            within('.js-pipeline-graph') do
              within(all('[data-testid="stage-column"]')[1]) do
                expect(page).to have_content('deploy')
                expect(page).to have_css('[data-testid="status_pending_borderless-icon"]')
              end
            end
          end
        end

        context 'when deploy job is a bridge to trigger a downstream pipeline' do
          let!(:deploy_job) do
            create(:ci_bridge, :created,
              ci_stage: deploy_stage,
              name: 'deploy',
              pipeline: pipeline,
              project: project,
              resource_group: resource_group
            )
          end

          it 'shows deploy job as waiting for resource' do
            subject

            within_testid('pipeline-header') do
              expect(page).to have_css('[data-testid="ci-icon"]', text: 'Waiting')
            end

            within('.js-pipeline-graph') do
              within(all('[data-testid="stage-column"]')[1]) do
                expect(page).to have_content('deploy')
                expect(page).to have_css('[data-testid="status_pending_borderless-icon"]')
              end
            end
          end
        end
      end
    end
  end

  context 'when running all manual jobs in a stage whose name has a dot' do
    let_it_be(:project, freeze: false) { create(:project, :small_repo) }

    let(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', sha: project.commit.id) }
    let!(:manual_jobs) do
      pre_stage = create(:ci_stage, pipeline: pipeline, name: '.pre', status: 'manual', position: 0)

      %w[lint-config check-access].map do |name|
        create(:ci_build, :manual, pipeline: pipeline, ci_stage: pre_stage, name: name)
      end
    end

    before do
      visit project_pipeline_path(project, pipeline)
    end

    it 'starts every manual job in the stage', :sidekiq_inline, :aggregate_failures do
      # A click goes to a screen position, and the graph can still move while the page
      # loads, so the click can land on a job's own play button. Enter goes to the button.
      within_testid('stage-column-title', text: '.pre') do
        find_by_testid('ci-action-button').send_keys(:enter)
      end

      within_testid('stage-column', text: '.pre') do
        expect(page).to have_css('[data-testid="status_pending_borderless-icon"]', count: 2)
      end

      expect(page).to have_no_text(_('An error occurred while making the request.'))
      expect(manual_jobs.map(&:reload)).to all(be_pending)
    end
  end

  describe 'GET /:project/-/pipelines/:id/builds' do
    include_context 'pipeline builds'

    let_it_be(:project, freeze: false) { create(:project, :repository) }

    let(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', sha: project.commit.id) }

    before do
      visit builds_project_pipeline_path(project, pipeline)
    end

    context 'playing manual job' do
      before do
        within_testid 'jobs-tab-table' do
          click_button('Run')
        end
      end

      it 'marks the build as pending', :aggregate_failures do
        expect(page).to have_current_path(project_job_path(project, build_manual))

        expect(build_manual.reload).to be_pending
      end
    end
  end

  describe 'GET /:project/-/pipelines/:id/failures' do
    let(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', sha: '1234') }
    let(:pipeline_failures_page) { failures_project_pipeline_path(project, pipeline) }
    let!(:failed_build) { create(:ci_build, :failed, pipeline: pipeline) }

    subject { visit pipeline_failures_page }

    context 'with failed build' do
      before do
        failed_build.trace.set('4 examples, 1 failure')
      end

      context 'when user does have permission to retry build' do
        before do
          create(:protected_branch, :developers_can_merge, name: pipeline.ref, project: project)
        end

        it 'shows retry button for failed build' do
          subject

          within_testid('tab-failures', match: :first) do
            expect(page).to have_button('Retry')
          end
        end
      end
    end

    context 'without permission to access builds' do
      let(:role) { :guest }

      before do
        project.update!(public_builds: false)
      end

      context 'when accessing failed jobs page' do
        it 'renders a 404 page' do
          requests = inspect_requests { subject }

          expect(page).to have_title('Not Found')
          expect(requests.first.status_code).to eq(404)
        end
      end
    end

    context 'without failures' do
      before do
        failed_build.update!(status: :success)
      end

      it 'does not show the failure tab and displays the pipeline graph', :aggregate_failures do
        subject

        expect(page).to have_no_content('Failed Jobs')
        expect(page).to have_current_path(pipeline_path(pipeline))
        expect(page).to have_css('.js-pipeline-graph')
      end
    end
  end

  describe 'GET /:project/-/pipelines/latest' do
    let_it_be(:project, freeze: false) { create(:project, :repository) }

    let!(:pipeline) { create(:ci_pipeline, project: project, ref: 'master', sha: project.commit.id) }

    before do
      visit latest_project_pipelines_path(project)
    end

    it 'displays the pipeline graph with correct URL' do
      expect(page).to have_current_path("#{pipeline_path(pipeline)}/")
      expect(page).to have_css('.js-pipeline-graph')
    end
  end
end
