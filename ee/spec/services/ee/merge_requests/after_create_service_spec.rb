# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::AfterCreateService, feature_category: :code_review_workflow do
  # `freeze: false`: these `let_it_be` subjects can't be deep-frozen, and
  # `let_it_be_with_reload`/`refind` doesn't help (see gitlab-org/gitlab#602925).
  let_it_be(:merge_request, freeze: false) { create(:merge_request) }
  let_it_be(:project, freeze: false) { merge_request.target_project }

  let(:service_object) { described_class.new(project: project, current_user: merge_request.author) }

  describe '#execute' do
    subject(:execute) { service_object.execute(merge_request) }

    before do
      allow(::MergeRequests::NotifyApproversWorker).to receive(:perform_in)
    end

    it 'schedules approval notifications' do
      execute

      expect(::MergeRequests::NotifyApproversWorker).to have_received(:perform_in).with(10.seconds, merge_request.id)
    end

    it 'does not temporarily block MRs without approval rules' do
      expect(merge_request.approval_state).not_to receive(:temporarily_unapprove!)

      execute
    end

    describe 'policy synchronization' do
      it_behaves_like 'synchronizes policies for a merge request' do
        before do
          allow(merge_request).to receive(:pipeline_creating?).and_return(false)
        end
      end
    end

    it_behaves_like 'audits security policy branch bypass'

    describe 'schedule_duo_code_review' do
      let(:merge_request) { create(:merge_request) }
      let(:current_user) { merge_request.author }
      let(:ai_review_allowed) { true }

      before do
        allow(::Gitlab::Duo::CodeReview).to receive(:allowed_for_merge_request?)
          .with(user: current_user, merge_request: merge_request)
          .and_return(ai_review_allowed)
      end

      context 'when Duo Code Review bot is not assigned as a reviewer' do
        it 'does not call ::Llm::ReviewMergeRequestService' do
          expect(Llm::ReviewMergeRequestService).not_to receive(:new)

          execute
        end
      end

      context 'when Duo Code Review bot is assigned as a reviewer' do
        let(:duo_code_review_bot) { ::Users::Internal.in_organization(project.organization_id).duo_code_review_bot }

        before do
          merge_request.reviewers = [duo_code_review_bot]
        end

        context 'when AI review feature is not allowed' do
          let(:ai_review_allowed) { false }

          it 'does not call ::Llm::ReviewMergeRequestService' do
            expect(Llm::ReviewMergeRequestService).not_to receive(:new)

            execute
          end
        end

        context 'when AI review feature is allowed' do
          let(:ai_review_allowed) { true }

          it 'calls ::Llm::ReviewMergeRequestService' do
            expect_next_instance_of(Llm::ReviewMergeRequestService, current_user, merge_request) do |svc|
              expect(svc).to receive(:execute)
            end

            execute
          end
        end

        context 'when the params carry a Duo Code Review level' do
          let(:service_object) do
            described_class.new(
              project: project, current_user: current_user, params: { duo_code_review_depth: 'lite' }
            )
          end

          before do
            allow(::Gitlab::Duo::CodeReview).to receive(:dap?).and_return(true)
          end

          it 'enqueues the review with that level' do
            expect(::Ai::DuoWorkflows::CodeReview::StartReviewWorker)
              .to receive(:perform_async).with(merge_request.id, current_user.id, nil, 'lite')

            execute
          end
        end
      end
    end

    describe 'schedule_auto_security_review' do
      let(:worker) { ::Ai::FlowTriggers::AutomaticSecurityReviewWorker }
      let(:worker_params) { { auto_security_review: true } }
      let(:service_object) do
        described_class.new(project: project, current_user: create(:user), params: worker_params)
      end

      it 'enqueues the review, which the worker re-checks' do
        expect(worker).to receive(:perform_async).with(merge_request.id)

        execute
      end

      context 'when the flow service account was added by hand' do
        let(:worker_params) { {} }

        it 'does not enqueue the review, as the flow trigger already ran it' do
          expect(worker).not_to receive(:perform_async)

          execute
        end
      end

      describe 'IP address of the request that created the merge request', :clean_gitlab_redis_queues_metadata do
        let(:ip_address) { '203.0.113.7' }
        let(:job) { worker.jobs.last }

        subject(:execute_with_ip) { Gitlab::IpAddressState.with(ip_address) { execute } }

        it 'runs the review without it when another user created the merge request', :aggregate_failures do
          execute_with_ip

          expect(job).to include('args' => [merge_request.id])
          expect(job).not_to have_key('ip_address_state')
        end

        context 'when the author created the merge request' do
          let(:service_object) do
            described_class.new(project: project, current_user: merge_request.author, params: worker_params)
          end

          it 'runs the review with it, so the server-side turns it starts sign it' do
            execute_with_ip

            expect(job).to include('args' => [merge_request.id], 'ip_address_state' => ip_address)
          end

          context 'when the job runs without an IP, as for a merge request created by a push with push options' do
            let(:ip_address) { nil }

            it 'runs the review without it', :aggregate_failures do
              execute_with_ip

              expect(job).to include('args' => [merge_request.id])
              expect(job).not_to have_key('ip_address_state')
            end
          end
        end
      end
    end

    describe 'usage activity tracking' do
      let(:user) { merge_request.author }
      let(:event_name) { 'users_creating_merge_requests_with_security_policies' }

      context 'when project has no security policy configuration' do
        it "doesn't count event users_creating_merge_requests_with_security_policies" do
          expect(Gitlab::UsageDataCounters::HLLRedisCounter).not_to receive(:track_event).with(event_name, any_args)

          execute
        end
      end

      context 'with project security_orchestration_policy_configuration' do
        before do
          configuration = create(:security_orchestration_policy_configuration, project: project)
          create(:scan_result_policy_read, security_orchestration_policy_configuration: configuration, project: project)
        end

        it 'tracks users_creating_merge_requests_with_security_policies counter' do
          allow(Gitlab::UsageDataCounters::HLLRedisCounter).to receive(:track_event)
          expect(Gitlab::UsageDataCounters::HLLRedisCounter).to receive(:track_event).with(event_name, values: user.id)

          execute
        end
      end

      context "with group security_orchestration_policy_configuration" do
        let_it_be(:configuration) { create(:security_orchestration_policy_configuration, :namespace) }

        before do
          create(:scan_result_policy_read, security_orchestration_policy_configuration: configuration, project: project)
          project.update!(namespace: configuration.namespace)
        end

        it 'tracks users_creating_merge_requests_with_security_policies counter' do
          allow(Gitlab::UsageDataCounters::HLLRedisCounter).to receive(:track_event)
          expect(Gitlab::UsageDataCounters::HLLRedisCounter).to receive(:track_event).with(event_name, values: user.id)

          execute
        end
      end
    end

    context 'for audit events' do
      let_it_be(:project_bot) { create(:user, :project_bot, email: "bot@example.com") }
      let_it_be(:merge_request, freeze: false) { create(:merge_request, author: project_bot) }

      include_examples 'audit event logging' do
        let(:operation) { execute }
        let(:event_type) { 'merge_request_created_by_project_bot' }
        def fail_condition!
          expect(project_bot).to receive(:project_bot?).and_return(false)
        end
        let(:attributes) do
          {
            author_id: project_bot.id,
            entity_id: merge_request.target_project.id,
            entity_type: 'Project',
            details: {
              author_name: project_bot.name,
              event_name: 'merge_request_created_by_project_bot',
              target_id: merge_request.id,
              target_type: 'MergeRequest',
              target_details: {
                iid: merge_request.iid,
                id: merge_request.id,
                source_branch: merge_request.source_branch,
                target_branch: merge_request.target_branch
              }.to_s,
              author_class: project_bot.class.name,
              custom_message: "Created merge request #{merge_request.title}"
            }
          }
        end
      end
    end

    describe 'cross-reference author', :request_store do
      let_it_be(:human) { create(:user, developer_of: project) }
      let_it_be(:service_account) { create(:user, :ai_service_account, developer_of: project) }
      let_it_be(:mentioned_issue) { create(:issue, project: project) }
      let_it_be(:workflow) do
        create(:duo_workflows_workflow, project: project, user: human, service_account: service_account)
      end

      let_it_be(:merge_request, freeze: false) do
        create(:merge_request, :without_diffs, source_project: project, target_project: project,
          description: "Relates to #{mentioned_issue.to_reference}")
      end

      let(:service_object) { described_class.new(project: project, current_user: human) }
      let(:cross_reference_note) { mentioned_issue.notes.system.last }

      before do
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, human, context: :authentication)
      end

      context 'when a session created the merge request' do
        before do
          ::Ai::DuoWorkflows::WorkflowMergeRequest.ensure_link(
            workflow: workflow, artifact: merge_request, link_type: :created)
        end

        it 'authors the system note as the human' do
          execute

          expect(cross_reference_note.author).to eq(human)
        end

        context 'when agent_presence_note_author is disabled' do
          before do
            stub_feature_flags(agent_presence_note_author: false)
          end

          it 'authors the system note as the service account' do
            execute

            expect(cross_reference_note.author).to eq(service_account)
          end
        end
      end

      context 'when no session created the merge request' do
        it 'authors the system note as the service account' do
          execute

          expect(cross_reference_note.author).to eq(service_account)
        end
      end
    end
  end
end
