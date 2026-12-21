# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Governance::StopUserDuoSessionsService, feature_category: :ai_governance do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: create(:group, parent: group)) }
  let_it_be(:project) { create(:project, group: subgroup) }
  let_it_be(:other_group) { create(:group) }
  let_it_be(:other_project) { create(:project, group: other_group) }
  let_it_be(:user) { create(:user, developer_of: [group, other_group]) }
  let_it_be(:other_user) { create(:user, developer_of: group) }

  let(:session_model) { Ai::DuoWorkflows::Workflow }
  let(:status_service) { Ai::DuoWorkflows::UpdateWorkflowStatusService }

  subject(:service) { described_class.new(user: user, group: group) }

  def create_session(*traits, **attributes)
    create(:duo_workflows_workflow, *traits, user: user, project: project, **attributes)
  end

  def status_of(session)
    session.reload.human_status_name
  end

  def after_first_read
    done = false

    allow(session_model).to receive(:unattended_rows_for_user).and_wrap_original do |original, *args, **kwargs|
      original.call(*args, **kwargs).tap do
        next if done

        done = true
        yield
      end
    end
  end

  describe '#initialize' do
    using RSpec::Parameterized::TableSyntax

    where(:case_name, :given_user, :given_group) do
      'a missing user'                  | nil                 | ref(:group)
      'a user that is not persisted'    | ref(:new_user)      | ref(:group)
      'a record that is not a user'     | ref(:project)       | ref(:group)
      'a missing group'                 | ref(:user)          | nil
      'a group that is not persisted'   | ref(:user)          | ref(:new_group)
      'a subgroup'                      | ref(:user)          | ref(:subgroup)
      'a namespace that is not a group' | ref(:user)          | ref(:project_namespace)
    end

    with_them do
      let(:new_user) { build(:user) }
      let(:new_group) { build(:group) }
      let(:project_namespace) { project.project_namespace }

      it 'refuses it' do
        expect { described_class.new(user: given_user, group: given_group) }.to raise_error(ArgumentError)
      end
    end
  end

  describe '#execute' do
    context 'when the user has sessions of every kind' do
      let_it_be(:created) { create_session(:created) }
      let_it_be(:running) { create_session(:running) }
      let_it_be(:paused) { create_session(:paused) }
      let_it_be(:group_level) { create(:duo_workflows_workflow, :running, user: user, namespace: group) }
      let_it_be(:waiting) do
        %i[input_required plan_approval_required tool_call_approval_required idle].map { |s| create_session(s) }
      end

      let_it_be(:ended) { %i[finished failed stopped].map { |s| create_session(s, updated_at: 1.day.ago) } }
      let_it_be(:of_other_user) { create(:duo_workflows_workflow, :running, user: other_user, project: project) }
      let_it_be(:in_other_group) { create_session(:running, project: other_project) }
      let_it_be(:in_personal_project) do
        create_session(:running, project: create(:project, namespace: create(:user_namespace, owner: user)))
      end

      let_it_be(:external_agent) { create_session(:running, :external) }

      it 'stops the unattended sessions under the group and counts them', :aggregate_failures do
        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 4, failed_count: 0)
        expect([created, running, paused, group_level].map { |s| status_of(s) }).to all(eq('stopped'))
      end

      it 'leaves the sessions that wait for the user', :aggregate_failures do
        service.execute

        expect(waiting.map { |s| status_of(s) })
          .to eq(['input required', 'plan approval required', 'tool call approval required', 'idle'])
      end

      it 'does not write to a session that has ended' do
        expect { service.execute }.not_to change { ended.map { |s| s.reload.updated_at } }
      end

      it 'leaves the sessions of another user, group and personal namespace, and external agent sessions',
        :aggregate_failures do
        service.execute

        expect([of_other_user, in_other_group, in_personal_project, external_agent].map { |s| status_of(s) })
          .to all(eq('running'))
      end

      it 'stops nothing on a second run', :aggregate_failures do
        service.execute

        expect(status_service).not_to receive(:new)
        expect(described_class.new(user: user, group: group).execute.payload)
          .to eq(revoked_count: 0, failed_count: 0)
      end

      it 'stops each session through the status service, as the system', :aggregate_failures do
        stopped = []
        expect(status_service).to receive(:new).exactly(4).times.and_wrap_original do |original, **kwargs|
          stopped << kwargs[:workflow].id
          expect(kwargs.except(:workflow)).to eq(status_event: 'stop', current_user: user, skip_authorization: true)

          original.call(**kwargs)
        end
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'duo_session_stopped', author: status_service::SYSTEM_AUTHOR))
          .exactly(4).times

        service.execute

        expect(stopped).to eq([group_level, paused, running, created].map(&:id))
      end

      it 'sends no email' do
        expect { perform_enqueued_jobs { service.execute } }.not_to change { ActionMailer::Base.deliveries.count }
      end

      it 'logs the run once, with IDs and counts only' do
        expect(Gitlab::AppLogger).to receive(:info).once.with(
          hash_including(
            'message' => 'Duo sessions stopped for user',
            Labkit::Fields::GL_USER_ID => user.id,
            Labkit::Fields::GL_ROOT_NAMESPACE_ID => group.id,
            'revoked_count' => 4,
            'failed_count' => 0
          )
        )

        service.execute
      end
    end

    context 'when the user has no unattended session' do
      it 'succeeds with zero counts and stops nothing', :aggregate_failures do
        create_session(:finished)

        expect(status_service).not_to receive(:new)

        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 0, failed_count: 0)
      end
    end

    describe 'which users and sessions it takes' do
      it 'stops a session that only has the external environment: the agent type tells external agents apart' do
        session = create_session(:running, environment: :external)

        service.execute

        expect(status_of(session)).to eq('stopped')
      end

      it 'stops the sessions of a blocked user' do
        blocked_user = create(:user, :blocked)
        session = create(:duo_workflows_workflow, :running, user: blocked_user, project: project)

        described_class.new(user: blocked_user, group: group).execute

        expect(status_of(session)).to eq('stopped')
      end

      it 'stops the sessions of a user who is no longer a member of the group' do
        former_member = create(:user)
        session = create(:duo_workflows_workflow, :running, user: former_member, project: project)

        described_class.new(user: former_member, group: group).execute

        expect(status_of(session)).to eq('stopped')
      end

      it 'stops a session in an archived project' do
        session = create_session(:running, project: create(:project, :archived, group: group))

        service.execute

        expect(status_of(session)).to eq('stopped')
      end

      it 'leaves a session whose project has moved to another group' do
        moved_project = create(:project, group: group)
        session = create_session(:running, project: moved_project)
        moved_project.update!(namespace: other_group)

        expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 0)
        expect(status_of(session)).to eq('running')
      end

      it 'stops a session of the user and a child session that carries the ID of the user' do
        parent = create_session(:running)
        child = create_session(:running, parent_workflow: parent, trigger_source: :flow)

        service.execute

        expect([parent, child].map { |s| status_of(s) }).to all(eq('stopped'))
      end

      it 'stops a session of the user that a service account runs' do
        service_account = create(:user, :service_account, developer_of: group)
        session = create_session(:running, service_account: service_account)

        expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
        expect(status_of(session)).to eq('stopped')
      end

      context 'with an isolated organization' do
        let_it_be(:organization) { create(:organization, :isolated) }
        let_it_be(:isolated_group) { create(:group, organization: organization) }
        let_it_be(:isolated_project) { create(:project, group: isolated_group, organization: organization) }

        it 'stops a session of the organization the job runs in', :aggregate_failures do
          member = create(:user, organization: organization)
          session = create(:duo_workflows_workflow, :running, user: member, project: isolated_project)
          stub_current_data_context(organization: organization)

          expect(described_class.new(user: member, group: isolated_group).execute.payload)
            .to eq(revoked_count: 1, failed_count: 0)
          expect(status_of(session)).to eq('stopped')
        end
      end
    end

    describe 'pipelines' do
      let_it_be(:former_member) { create(:user) }

      let(:session) { create(:duo_workflows_workflow, :running, user: former_member, project: project) }
      let(:pipeline) { create(:ci_pipeline, :running, project: project) }
      let!(:build) { create(:ci_build, :running, pipeline: pipeline) }

      subject(:service) { described_class.new(user: former_member, group: group) }

      before do
        create(:duo_workflows_workload, workflow: session, workload: create(:ci_workload, pipeline: pipeline))
      end

      it 'cancels the pipeline of a session whose user may not cancel it', :aggregate_failures do
        expect(Ability.allowed?(former_member, :cancel_pipeline, pipeline)).to be(false)

        service.execute

        expect(build.reload.status).to be_in(%w[canceling canceled])
      end

      it 'also queues the cancel the status service does for every stop' do
        expect(Ai::DuoWorkflows::CancelAssociatedPipelinesWorker)
          .to receive(:perform_async).with(session.id, former_member.id)

        service.execute
      end

      it 'cancels the pipeline and counts the session when the status service raises after the stop was saved',
        :aggregate_failures do
        allow(Ai::DuoWorkflows::SyncSessionArtifactWorker).to receive(:enqueue).and_raise(ArgumentError, 'late')
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(ArgumentError), user_id: former_member.id, group_id: group.id, workflow_id: session.id)

        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 1, failed_count: 0)
        expect(build.reload.status).to be_in(%w[canceling canceled])
      end

      it 'leaves a pipeline that has finished' do
        pipeline.update_column(:status, 'success')

        expect { service.execute }.not_to change { build.reload.status }
      end

      it 'leaves a pipeline the session is linked to but does not run in' do
        linked_build = create(:ci_build, :running, pipeline: create(:ci_pipeline, :running, project: project))
        create(:duo_workflows_workflow_pipeline, workflow: session, pipeline: linked_build.pipeline)

        expect { service.execute }.not_to change { linked_build.reload.status }
      end

      it 'cancels the pipeline before the stop, so a run that ends in between leaves no job running' do
        allow_next_instance_of(status_service) do |instance|
          allow(instance).to receive(:execute) do
            expect(build.reload.status).to be_in(%w[canceling canceled])

            raise ArgumentError, 'killed'
          end
        end

        service.execute
      end

      it 'leaves the pipeline of a session that ended before it was read again' do
        after_first_read { session.update_column(:status, 3) }

        expect { service.execute }.not_to change { build.reload.status }
      end

      context 'when the cancel of one of two pipelines raises' do
        let(:other_build) { create(:ci_build, :running, pipeline: create(:ci_pipeline, :running, project: project)) }
        let(:failures) { [] }

        before do
          create(:duo_workflows_workload, workflow: session,
            workload: create(:ci_workload, pipeline: other_build.pipeline))

          allow(Ci::CancelPipelineService).to receive(:new).and_wrap_original do |original, **kwargs|
            original.call(**kwargs).tap do |cancel|
              next unless kwargs[:pipeline].id == pipeline.id && failures.size < times

              allow(cancel).to receive(:force_execute) do
                failures << true
                raise ArgumentError, 'cancel failed'
              end
            end
          end
        end

        context 'with every try' do
          let(:times) { described_class::MAX_PASSES }

          it 'leaves the session, cancels the other pipeline, and tracks each try', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_exception).exactly(times).times.with(
              an_instance_of(ArgumentError),
              user_id: former_member.id, group_id: group.id, workflow_id: session.id, pipeline_id: pipeline.id
            )

            response = service.execute

            expect(response).to be_error
            expect(response.payload).to eq(revoked_count: 0, failed_count: 1)
            expect(status_of(session)).to eq('running')
            expect(other_build.reload.status).to be_in(%w[canceling canceled])
          end
        end

        context 'with the first try only' do
          let(:times) { 1 }

          it 'cancels it and stops the session on the next pass', :aggregate_failures do
            response = service.execute

            expect(response).to be_success
            expect(response.payload).to eq(revoked_count: 1, failed_count: 0)
            expect(build.reload.status).to be_in(%w[canceling canceled])
          end
        end
      end
    end

    describe 'reads' do
      before do
        stub_const("#{described_class}::READ_LIMIT", 2)
      end

      it 'stops the sessions under the group that come after a read full of sessions in another group',
        :aggregate_failures do
        sessions = create_list(:duo_workflows_workflow, 3, :running, user: user, project: project)
        create_list(:duo_workflows_workflow, 2, :running, user: user, project: other_project)

        expect(service.execute.payload).to eq(revoked_count: 3, failed_count: 0)
        expect(sessions.map { |s| status_of(s) }).to all(eq('stopped'))
      end

      it 'looks up the group of more sessions than one slice holds' do
        stub_const("#{described_class}::SLICE_SIZE", 2)
        create_list(:duo_workflows_workflow, 3, :running, user: user, project: project)

        expect(session_model).to receive(:row_ids_in_root_namespace).twice.and_call_original

        expect(service.execute.payload).to eq(revoked_count: 3, failed_count: 0)
      end
    end

    describe 'sessions that change during the run' do
      it 'stops a session created after a read', :aggregate_failures do
        create_session(:running)
        late = nil
        after_first_read { late = create_session(:created) }

        expect(service.execute.payload).to eq(revoked_count: 2, failed_count: 0)
        expect(status_of(late)).to eq('stopped')
      end

      it 'leaves a session that finished between the read and the stop, and does not count it',
        :aggregate_failures do
        session = create_session(:running)
        after_first_read { session.update_column(:status, 3) }

        expect(status_service).not_to receive(:new)
        expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 0)
        expect(status_of(session)).to eq('finished')
      end

      context 'when a session is created during every pass' do
        before do
          create_session(:running)
          allow(session_model).to receive(:unattended_rows_for_user).and_wrap_original do |original, *args, **opts|
            original.call(*args, **opts).tap { create_session(:created) }
          end
        end

        it 'ends at the pass limit and reports what is left', :aggregate_failures do
          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:stop_incomplete)
          expect(response.message).to eq(described_class::INCOMPLETE_MESSAGE)
          expect(response.payload).to eq(revoked_count: 3, failed_count: 1)
        end

        it 'logs the run as a warning' do
          expect(Gitlab::AppLogger).to receive(:warn).once.with(
            hash_including(
              'message' => 'Not all Duo sessions were stopped for user',
              Labkit::Fields::GL_USER_ID => user.id,
              Labkit::Fields::GL_ROOT_NAMESPACE_ID => group.id,
              'revoked_count' => 3,
              'failed_count' => 1
            )
          )

          service.execute
        end
      end

      context 'when the last pass allowed stops the last sessions' do
        it 'succeeds: the count of sessions left stands in for the pass that finds nothing',
          :aggregate_failures do
          stub_const("#{described_class}::MAX_PASSES", 1)
          create_session(:running)

          response = service.execute

          expect(response).to be_success
          expect(response.payload).to eq(revoked_count: 1, failed_count: 0)
        end
      end
    end

    describe 'the runtime limit' do
      it 'does not take a pass that ran out of time before its first session for one that found nothing',
        :aggregate_failures do
        session = create_session(:running)
        clock = 0.0
        allow(::Gitlab::Metrics::System).to receive(:monotonic_time) { clock }
        after_first_read { clock += described_class::MAX_RUNTIME.to_f + 1 }

        response = service.execute

        expect(response).to be_error
        expect(response.payload).to eq(revoked_count: 0, failed_count: 1)
        expect(status_of(session)).to eq('running')
        expect(session_model).to have_received(:unattended_rows_for_user).twice
      end

      it 'reads no further once the limit has passed, except to count what is left', :aggregate_failures do
        stub_const("#{described_class}::READ_LIMIT", 2)
        create_list(:duo_workflows_workflow, 5, :running, user: user, project: project)
        clock = 0.0
        allow(::Gitlab::Metrics::System).to receive(:monotonic_time) { clock }
        after_first_read { clock += described_class::MAX_RUNTIME.to_f + 1 }

        expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 5)
        expect(session_model).to have_received(:unattended_rows_for_user).exactly(4).times
      end

      it 'ends the run when the limit has passed and reports what is left', :aggregate_failures do
        sessions = create_list(:duo_workflows_workflow, 3, :running, user: user, project: project)
        clock = 0.0
        allow(::Gitlab::Metrics::System).to receive(:monotonic_time) { clock }
        allow_next_instances_of(status_service, 3) do |instance|
          allow(instance).to receive(:execute).and_wrap_original do |original|
            original.call.tap { clock += (described_class::MAX_RUNTIME.to_f / 2) + 1 }
          end
        end

        response = service.execute

        expect(response).to be_error
        expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
        expect(sessions.map { |s| status_of(s) }).to eq(%w[running stopped stopped])
      end
    end

    describe 'where it runs' do
      it 'refuses to run inside a transaction and stops nothing', :aggregate_failures do
        session = create_session(:running)

        expect { ApplicationRecord.transaction { service.execute } }
          .to raise_error(described_class::InsideTransactionError)
        expect(status_of(session)).to eq('running')
      end

      it 'refuses to run inside a transaction on the CI database and stops nothing', :aggregate_failures do
        session = create_session(:running)

        expect { Ci::ApplicationRecord.transaction { service.execute } }
          .to raise_error(described_class::InsideTransactionError)
        expect(status_of(session)).to eq('running')
      end

      context 'when another run holds the lease', :clean_gitlab_redis_shared_state do
        let(:lease_key) { "ai_governance:stop_user_duo_sessions:user:#{user.id}:group:#{group.id}" }
        let(:lease) { Gitlab::ExclusiveLease.new(lease_key, timeout: described_class::LEASE_TTL) }
        let!(:session) { create_session(:running) }

        it 'stops nothing and reports the sessions left when the run ahead outlasts the wait', :aggregate_failures do
          lease.try_obtain
          allow_next_instance_of(Gitlab::ExclusiveLeaseHelpers::SleepingLock) do |lock|
            allow(lock).to receive(:sleep)
          end
          expect(status_service).not_to receive(:new)
          expect(Gitlab::AppLogger).to receive(:warn)
            .with(hash_including('message' => 'Another run is stopping the Duo sessions for user'))

          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:already_running)
          expect(response.payload).to eq(revoked_count: 0, failed_count: 1)
          expect(status_of(session)).to eq('running')
        end

        it 'runs once a short run ahead has ended' do
          uuid = lease.try_obtain
          allow_next_instance_of(Gitlab::ExclusiveLeaseHelpers::SleepingLock) do |lock|
            allow(lock).to receive(:sleep) { Gitlab::ExclusiveLease.cancel(lease_key, uuid) }
          end

          expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
        end

        it 'is not held back by a run for another group' do
          create_session(:running, project: other_project)
          other_run = nil
          after_first_read { other_run ||= described_class.new(user: user, group: other_group).execute }

          expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
          expect(other_run.payload).to eq(revoked_count: 1, failed_count: 0)
        end

        it 'gives the lease back after the run' do
          service.execute

          expect(lease.try_obtain).to be_present
        end
      end

      context 'with the primary' do
        let(:main_session) { ::Gitlab::Database::LoadBalancing::SessionMap.current(session_model.load_balancer) }
        let(:ci_session) { ::Gitlab::Database::LoadBalancing::SessionMap.current(Ci::ApplicationRecord.load_balancer) }
        let(:primary_in_use) { [] }

        before do
          [main_session, ci_session].uniq.each do |session|
            allow(session).to receive(:use_primary).and_wrap_original do |original, &block|
              primary_in_use << session
              original.call(&block)
            ensure
              primary_in_use.delete(session)
            end
          end
        end

        it 'reads the pipelines of a session on the primary of the CI database', :aggregate_failures do
          create_session(:running)
          read = false
          allow_next_found_instance_of(session_model) do |found|
            allow(found).to receive(:associated_pipelines).and_wrap_original do |original|
              read = true
              expect(primary_in_use).to include(ci_session)

              original.call
            end
          end

          service.execute

          expect(read).to be(true)
        end

        it 'reads the sessions, and counts the ones left, on the primary', :aggregate_failures do
          create_session(:running)
          allow_next_instance_of(status_service) do |instance|
            allow(instance).to receive(:execute).and_return(ServiceResponse.error(message: 'refused'))
          end
          reads = 0
          allow(session_model).to receive(:unattended_rows_for_user).and_wrap_original do |original, *args, **opts|
            reads += 1
            expect(primary_in_use).to include(main_session)

            original.call(*args, **opts)
          end

          expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 1)
          expect(reads).to eq(described_class::MAX_PASSES + 1)
        end
      end
    end

    describe 'failures' do
      let_it_be(:sessions) { create_list(:duo_workflows_workflow, 3, :running, user: user, project: project) }

      context 'when the status service raises for a session once' do
        it 'stops the session on the next pass', :aggregate_failures do
          raised = false
          allow(status_service).to receive(:new).and_wrap_original do |original, **kwargs|
            if kwargs[:workflow].id == sessions.second.id && !raised
              raised = true
              raise ActiveRecord::LockWaitTimeout
            end

            original.call(**kwargs)
          end

          response = service.execute

          expect(response).to be_success
          expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
        end
      end

      context 'when the status service refuses one session' do
        before do
          allow(status_service).to receive(:new).and_wrap_original do |original, **kwargs|
            next original.call(**kwargs) unless kwargs[:workflow].id == sessions.second.id

            instance_double(status_service, execute: ServiceResponse.error(message: 'refused'))
          end
        end

        it 'tracks the refusal on every pass, goes on, and reports the session as failed', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).exactly(described_class::MAX_PASSES).times.with(
            an_instance_of(described_class::StopRefusedError).and(having_attributes(message: 'refused')),
            user_id: user.id, group_id: group.id, workflow_id: sessions.second.id
          )

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
          expect(sessions.map { |s| status_of(s) }).to eq(%w[stopped running stopped])
        end
      end

      context 'when the status service cannot lock the mailbox of a session once' do
        it 'stops the session on the next pass and reports no error of its own', :aggregate_failures do
          busy = false
          allow(Ai::DuoWorkflows::Event).to receive(:return_queued_mailbox_messages)
            .and_wrap_original do |original, workflow:|
            if workflow.id == sessions.second.id && !busy
              busy = true
              raise Ai::DuoWorkflows::Event::MailboxLockTimeoutError
            end

            original.call(workflow: workflow)
          end

          expect(Gitlab::ErrorTracking).to receive(:track_exception).once.with(
            an_instance_of(Ai::DuoWorkflows::Event::MailboxLockTimeoutError), workflow_id: sessions.second.id
          )

          response = service.execute

          expect(busy).to be(true)
          expect(response).to be_success
          expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
        end
      end

      context 'when the pipelines of one session cannot be read' do
        before do
          allow_next_found_instance_of(session_model) do |found|
            allow(found).to receive(:associated_pipelines).and_wrap_original do |original|
              raise ActiveRecord::QueryCanceled if found.id == sessions.last.id

              original.call
            end
          end
        end

        it 'leaves that session, tracks it on every pass, and stops the others', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).exactly(described_class::MAX_PASSES).times.with(
            an_instance_of(ActiveRecord::QueryCanceled),
            user_id: user.id, group_id: group.id, workflow_id: sessions.last.id
          )

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
          expect(sessions.map { |s| status_of(s) }).to eq(%w[stopped stopped running])
        end
      end

      context 'when the status service raises for one session' do
        before do
          allow(status_service).to receive(:new).and_wrap_original do |original, **kwargs|
            raise ArgumentError, 'stop failed' if kwargs[:workflow].id == sessions.second.id

            original.call(**kwargs)
          end
        end

        it 'tracks it on every pass, goes on, and reports the session as failed', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(an_instance_of(ArgumentError), user_id: user.id, group_id: group.id, workflow_id: sessions.second.id)
            .exactly(described_class::MAX_PASSES).times

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
        end
      end

      context 'when the status service reports success for a session it did not stop' do
        it 'tries the session once and reports it as failed', :aggregate_failures do
          expect(status_service).to receive(:new).exactly(3).times.and_wrap_original do |original, **kwargs|
            next original.call(**kwargs) unless kwargs[:workflow].id == sessions.second.id

            instance_double(status_service, execute: ServiceResponse.success)
          end

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
        end
      end

      context 'when the second read fails' do
        before do
          stub_const("#{described_class}::READ_LIMIT", 2)
          calls = 0
          allow(session_model).to receive(:unattended_rows_for_user).and_wrap_original do |original, *args, **opts|
            calls += 1
            raise ActiveRecord::QueryCanceled if calls == 2

            original.call(*args, **opts)
          end
        end

        it 'reports what it stopped and what is left, and tracks the error once', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).once
            .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, group_id: group.id, revoked_count: 2)

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
        end
      end

      context 'when a read fails and nothing is left' do
        it 'succeeds: the count of sessions left stands in for the pass that finds nothing', :aggregate_failures do
          calls = 0
          allow(session_model).to receive(:unattended_rows_for_user).and_wrap_original do |original, *args, **opts|
            calls += 1
            raise ActiveRecord::QueryCanceled if calls == 2

            original.call(*args, **opts)
          end

          expect(Gitlab::ErrorTracking).to receive(:track_exception).once
            .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, group_id: group.id, revoked_count: 3)

          response = service.execute

          expect(response).to be_success
          expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
        end
      end

      context 'when the sessions left cannot be counted either' do
        it 'tracks both errors with what was stopped, and raises the second', :aggregate_failures do
          allow(session_model).to receive(:unattended_rows_for_user).and_raise(ActiveRecord::QueryCanceled)

          expect(Gitlab::ErrorTracking).to receive(:track_exception).twice
            .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, group_id: group.id, revoked_count: 0)

          expect { service.execute }.to raise_error(ActiveRecord::QueryCanceled)
        end
      end
    end
  end
end
