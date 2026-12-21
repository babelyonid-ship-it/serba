# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ServiceAccountProjectMemberBulkAddService, feature_category: :ai_catalog_curation do
  include ExclusiveLeaseHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:project1) { create(:project) }
  let_it_be(:project2) { create(:project) }
  let_it_be(:service_account1) { create(:user, :service_account) }
  let_it_be(:service_account2) { create(:user, :service_account) }

  let(:memberships) do
    [
      { project: project1, service_account: service_account1 },
      { project: project2, service_account: service_account1 },
      { project: project1, service_account: service_account2 }
    ]
  end

  subject(:execute) { described_class.new(memberships, current_user: current_user).execute }

  describe '#execute' do
    it 'adds each service account as a developer of its project' do
      expect { execute }.to change { ProjectMember.count }.by(3)

      expect(ProjectMember.for_users([service_account1, service_account2]).pluck(:source_id, :user_id))
        .to contain_exactly(
          [project1.id, service_account1.id],
          [project2.id, service_account1.id],
          [project1.id, service_account2.id]
        )
      expect(ProjectMember.find_by(source: project1, user: service_account1)).to have_attributes(
        access_level: Gitlab::Access::DEVELOPER,
        created_by_id: current_user.id,
        member_namespace_id: project1.project_namespace_id
      )
    end

    it 'adds a developer project authorization for each membership' do
      execute

      expect(ProjectAuthorization.for_user([service_account1, service_account2]).pluck(:project_id, :user_id,
        :access_level)).to contain_exactly(
          [project1.id, service_account1.id, Gitlab::Access::DEVELOPER],
          [project2.id, service_account1.id, Gitlab::Access::DEVELOPER],
          [project1.id, service_account2.id, Gitlab::Access::DEVELOPER]
        )
    end

    context 'when a service account inherits a lower role from a group' do
      let_it_be(:group) { create(:group) }
      let_it_be(:group_project) { create(:project, group: group) }

      let(:memberships) do
        [
          { project: group_project, service_account: service_account1 },
          { project: project1, service_account: service_account1 }
        ]
      end

      before_all do
        group.add_guest(service_account1)
      end

      it 'raises the project authorization to Developer' do
        expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
          .to eq(Gitlab::Access::GUEST)

        execute

        expect(ProjectAuthorization.for_user(service_account1).pluck(:project_id, :access_level)).to contain_exactly(
          [group_project.id, Gitlab::Access::DEVELOPER],
          [project1.id, Gitlab::Access::DEVELOPER]
        )
      end

      it 'recalculates only the projects with an existing authorization' do
        expect_next_instance_of(Authz::ProjectAuthorizations::WriteBatchService, user_id: service_account1.id) do |s|
          expect(s).to receive(:execute).with([group_project.id]).and_call_original
        end

        execute
      end

      context 'when the refresh queue replaces the projects Sidekiq refresh' do
        before do
          stub_feature_flags(authz_refresh_sidekiq_projects: false)
        end

        it 'raises the project authorization to Developer' do
          expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
            .to eq(Gitlab::Access::GUEST)

          execute

          expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
            .to eq(Gitlab::Access::DEVELOPER)
        end
      end

      context 'when the inherited role is higher than Developer' do
        before_all do
          group.add_maintainer(service_account1)
        end

        it 'keeps the higher project authorization' do
          expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
            .to eq(Gitlab::Access::MAINTAINER)

          execute

          expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
            .to eq(Gitlab::Access::MAINTAINER)
        end
      end

      context 'when a later service account fails to get the lock' do
        let(:memberships) do
          [
            { project: group_project, service_account: service_account1 },
            { project: project1, service_account: service_account2 }
          ]
        end

        before do
          stub_const("#{described_class}::LOCK_RETRIES", 0)
          stub_exclusive_lease_taken(
            "ai:service_account_project_member_bulk_add:#{service_account2.id}", timeout: 1.minute
          )
        end

        it 'still raises the authorizations of the earlier batches' do
          expect { execute }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

          expect(ProjectAuthorization.find_by(project: group_project, user: service_account1).access_level)
            .to eq(Gitlab::Access::DEVELOPER)
        end
      end

      context 'when the recalculation times out on the lock' do
        before do
          allow_next_instance_of(Authz::ProjectAuthorizations::WriteBatchService) do |service|
            allow(service).to receive(:execute).and_raise(ActiveRecord::LockWaitTimeout, 'lock timeout')
          end
        end

        it 'logs the timeout and still adds the members', :aggregate_failures do
          expect(Gitlab::AppJsonLogger).to receive(:warn).with(
            hash_including(
              event: 'project_authorizations_refresh_lock_timeout',
              Labkit::Fields::GL_USER_ID.to_sym => service_account1.id
            )
          )

          expect(execute).to be_success
          expect(group_project.project_members.find_by(user: service_account1)).to be_present
        end
      end
    end

    context 'when the refresh queue replaces the projects Sidekiq refresh' do
      before do
        stub_feature_flags(authz_refresh_sidekiq_projects: false)
      end

      it 'queues refresh events and writes the project authorizations through the per-user lock', :aggregate_failures do
        expect(ProjectAuthorization).not_to receive(:insert_all)

        expect { execute }.to change { Authz::ProjectAuthorizations::RefreshEvent.user_in_project.count }.by(3)
        expect(ProjectAuthorization.for_user([service_account1, service_account2]).pluck(:project_id, :access_level))
          .to contain_exactly(
            [project1.id, Gitlab::Access::DEVELOPER],
            [project2.id, Gitlab::Access::DEVELOPER],
            [project1.id, Gitlab::Access::DEVELOPER]
          )
      end
    end

    it 'checks existing memberships on the primary' do
      expect(::Gitlab::Database::LoadBalancing::SessionMap.current(ProjectMember.load_balancer))
        .to receive(:use_primary).at_least(:once).and_call_original

      execute
    end

    it 'returns the added memberships' do
      expect(execute).to be_success
      expect(execute.payload[:added]).to match_array(memberships)
    end

    context 'with one service account on several projects' do
      let(:memberships) do
        [
          { project: project2, service_account: service_account1 },
          { project: project1, service_account: service_account1 }
        ]
      end

      it 'checks without the lock, then locks each project in id order and checks again' do
        expect(ProjectMember).to receive(:in_projects).ordered.and_call_original
        expect(Member).to receive(:lock_source).with(project1).ordered.and_call_original
        expect(Member).to receive(:lock_source).with(project2).ordered.and_call_original
        expect(ProjectMember).to receive(:in_projects).ordered.and_call_original

        execute
      end
    end

    context 'when lock_member_creation is disabled' do
      before do
        stub_feature_flags(lock_member_creation: false)
      end

      it 'does not lock the projects' do
        expect(Member).not_to receive(:lock_source)

        expect { execute }.to change { ProjectMember.count }.by(3)
      end
    end

    context 'when a service account is already a member of the project' do
      before do
        create(:project_member, :reporter, source: project1, user: service_account1)
      end

      it 'skips that membership without changing its access level' do
        expect { execute }.to change { ProjectMember.count }.by(2)

        expect(ProjectMember.find_by(source: project1, user: service_account1).access_level)
          .to eq(Gitlab::Access::REPORTER)
      end

      it 'does not return the skipped membership' do
        expect(execute.payload[:added]).to contain_exactly(
          { project: project2, service_account: service_account1 },
          { project: project1, service_account: service_account2 }
        )
      end
    end

    context 'when inserting the project authorizations fails' do
      before do
        allow(ProjectAuthorization).to receive(:insert_all).and_raise(ActiveRecord::StatementInvalid)
      end

      it 'does not keep the inserted members' do
        expect { execute }.to raise_error(ActiveRecord::StatementInvalid).and not_change { ProjectMember.count }
      end
    end

    context 'when every service account is already a member of its project' do
      before do
        memberships.each do |membership|
          create(:project_member, :developer, source: membership[:project], user: membership[:service_account])
        end
      end

      it 'does not insert anything' do
        expect(ProjectMember).not_to receive(:insert_all)
        expect(ProjectAuthorization).not_to receive(:insert_all)

        expect(execute.payload[:added]).to be_empty
      end

      it 'checks once per service account, without taking a lock', :aggregate_failures do
        expect_next_instance_of(described_class) do |service|
          expect(service).not_to receive(:in_lock)
        end
        expect(Member).not_to receive(:lock_source)

        recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) { execute }

        expect(recorder.log.grep(/FROM "members"/).size).to eq(2)
      end

      context 'with more memberships for a service account than BATCH_SIZE' do
        before do
          stub_const("#{described_class}::BATCH_SIZE", 1)
        end

        it 'checks each batch separately, for one service account and at most BATCH_SIZE projects',
          :aggregate_failures do
          recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) { execute }
          member_queries = recorder.log.grep(/FROM "members"/)

          expect(member_queries).to all(match(/"members"."source_id" = \d+ AND "members"."user_id" = \d+/))
          expect(member_queries.size).to eq(3)
        end
      end
    end

    context 'when another job holds the lock for a service account' do
      before do
        stub_const("#{described_class}::LOCK_RETRIES", 0)
        stub_exclusive_lease_taken(
          "ai:service_account_project_member_bulk_add:#{service_account1.id}", timeout: 1.minute
        )
      end

      it 'raises without adding members for that service account' do
        expect { execute }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

        expect(ProjectMember.for_users(service_account1)).to be_empty
      end
    end

    context 'when the same membership is passed more than once' do
      let(:memberships) do
        [
          { project: project1, service_account: service_account1 },
          { project: project1, service_account: service_account1 }
        ]
      end

      it 'adds it once' do
        expect { execute }.to change { ProjectMember.count }.by(1)
      end
    end

    context 'when memberships span more than one batch' do
      before do
        stub_const("#{described_class}::BATCH_SIZE", 2)
      end

      it 'adds all of them' do
        expect { execute }.to change { ProjectMember.count }.by(3)
      end
    end

    context 'without a current user' do
      subject(:execute) { described_class.new(memberships).execute }

      it 'adds the members without a creator' do
        execute

        expect(ProjectMember.find_by(source: project1, user: service_account1).created_by_id).to be_nil
      end
    end

    it 'waits for each lock as long as a web request would' do
      expect_next_instance_of(described_class) do |service|
        expect(service).to receive(:in_lock)
          .with(anything, ttl: 1.minute, retries: 50, sleep_sec: 0.05.seconds).twice.and_call_original
      end

      execute
    end

    context 'with wait_for_expiry' do
      subject(:execute) do
        described_class.new(memberships, current_user: current_user, wait_for_expiry: true).execute
      end

      shared_examples 'waits for each lock until any holder would have expired' do
        it 'waits for each lock until any holder would have expired' do
          expect_next_instance_of(described_class) do |service|
            expect(service).to receive(:in_lock).twice.and_wrap_original do |original, key, **options, &blk|
              # SleepingLock stops after MAX_ATTEMPTS, however many retries it's given.
              attempts = [options[:retries] + 1, Gitlab::ExclusiveLeaseHelpers::SleepingLock::MAX_ATTEMPTS].min

              expect((attempts - 1) * options[:sleep_sec]).to be >= options[:ttl]
              original.call(key, **options, &blk)
            end
          end

          execute
        end
      end

      it_behaves_like 'waits for each lock until any holder would have expired'

      context 'when the poll does not divide the expiry' do
        before do
          stub_const("#{described_class}::BACKGROUND_LOCK_SLEEP", 7.seconds)
        end

        it_behaves_like 'waits for each lock until any holder would have expired'
      end
    end

    context 'when there are no memberships' do
      let(:memberships) { [] }

      it 'adds nothing, without a query', :aggregate_failures do
        expect(ActiveRecord::QueryRecorder.new { execute }.count).to eq(0)
        expect(execute.payload[:added]).to be_empty
      end
    end
  end
end
