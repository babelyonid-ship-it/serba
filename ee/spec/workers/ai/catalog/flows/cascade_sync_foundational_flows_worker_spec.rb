# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::Flows::CascadeSyncFoundationalFlowsWorker, :clean_gitlab_redis_shared_state,
  feature_category: :ai_abstraction_layer do
  include ExclusiveLeaseHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:subgroup, freeze: false) { create(:group, parent: group) }
  let_it_be(:project, freeze: false) { create(:project, group: group) }
  let_it_be(:subgroup_project, freeze: false) { create(:project, group: subgroup) }

  subject(:worker) { described_class.new }

  describe '#perform' do
    let(:seed_service) { instance_double(Ai::Catalog::Flows::SeedFoundationalFlowsService) }
    let(:sync_service) { instance_double(Ai::Catalog::Flows::SyncFoundationalFlowsService) }
    let(:batch_sync_service) { instance_double(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService) }
    let(:sync_failures) { [] }
    let(:sync_result) { ServiceResponse.success(payload: { successful_count: 0, failures: sync_failures }) }

    before do
      allow(Ai::Catalog::Flows::SeedFoundationalFlowsService).to receive(:new).and_return(seed_service)
      allow(seed_service).to receive(:execute)

      allow(Ai::Catalog::Flows::SyncFoundationalFlowsService).to receive(:new).and_return(sync_service)
      allow(sync_service).to receive(:execute).and_return(sync_result)

      allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new).and_return(batch_sync_service)
      allow(batch_sync_service).to receive(:execute)
    end

    it 'seeds foundational flows' do
      expect(Ai::Catalog::Flows::SeedFoundationalFlowsService)
        .to receive(:new).with(no_args).and_return(seed_service)
      expect(seed_service).to receive(:execute)

      worker.perform(group.id, user.id, nil)
    end

    it 'syncs the parent group' do
      expect(Ai::Catalog::Flows::SyncFoundationalFlowsService)
        .to receive(:new).with(group, current_user: user)
                         .and_return(sync_service)
      expect(sync_service).to receive(:execute)

      worker.send(:sync_groups, group, user)
    end

    context 'when user_id is not provided' do
      it 'passes nil as current_user to the services' do
        expect(Ai::Catalog::Flows::SeedFoundationalFlowsService)
          .to receive(:new).with(no_args).and_return(seed_service)

        expect(Ai::Catalog::Flows::SyncFoundationalFlowsService)
          .to receive(:new).with(group, current_user: nil)
                           .and_return(sync_service)

        worker.perform(group.id, nil, nil)
      end
    end

    context 'when user does not exist' do
      it 'passes nil as current_user to the services' do
        expect(Ai::Catalog::Flows::SeedFoundationalFlowsService)
          .to receive(:new).with(no_args).and_return(seed_service)

        expect(Ai::Catalog::Flows::SyncFoundationalFlowsService)
          .to receive(:new).with(group, current_user: nil)
                           .and_return(sync_service)

        worker.perform(group.id, non_existing_record_id, nil)
      end
    end

    context 'when group does not exist' do
      it 'does not call any service' do
        expect(Ai::Catalog::Flows::SeedFoundationalFlowsService).not_to receive(:new)
        expect(Ai::Catalog::Flows::SyncFoundationalFlowsService).not_to receive(:new)

        worker.perform(non_existing_record_id, user.id)
        worker.perform(non_existing_record_id, user.id, nil)
      end
    end

    context 'when the group sync is rate limited' do
      let(:sync_failures) { [{ catalog_item_id: 1, reason: :rate_limited }] }
      let(:retry_lease_key) { "ai_catalog_cascade_sync_foundational_flows:rate_limited_retry:#{group.id}" }

      before do
        stub_exclusive_lease(retry_lease_key, timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
      end

      it 'syncs the group again after the retry delay' do
        expect(described_class).to receive(:perform_in)
          .with(described_class::RATE_LIMITED_RETRY_DELAY, group.id, user.id)

        worker.perform(group.id, user.id, nil)
      end

      context 'when a retry is already scheduled for the group' do
        before do
          stub_exclusive_lease_taken(retry_lease_key, timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
        end

        it 'does not schedule another retry' do
          expect(described_class).not_to receive(:perform_in)

          worker.perform(group.id, user.id, nil)
        end
      end

      context 'when the cascade_sync_foundational_flows_in_short_runs flag is disabled' do
        before do
          stub_feature_flags(cascade_sync_foundational_flows_in_short_runs: false)
        end

        it 'syncs the group again after the retry delay' do
          expect(described_class).to receive(:perform_in)
            .with(described_class::RATE_LIMITED_RETRY_DELAY, group.id, user.id)

          worker.perform(group.id, user.id, nil)
        end
      end
    end

    context 'when the group sync fails for another reason' do
      let(:sync_failures) { [{ catalog_item_id: 1, reason: :consumer_creation_failed }] }

      it 'does not schedule a retry' do
        expect(described_class).not_to receive(:perform_in)

        worker.perform(group.id, user.id, nil)
      end
    end

    context 'when group has enabled flows with parent consumers' do
      let_it_be(:catalog_item) { create(:ai_catalog_item, :flow, :with_foundational_flow_reference) }
      let_it_be(:service_account) { create(:user, :service_account, provisioned_by_group: group) }
      let_it_be(:parent_consumer) do
        create(:ai_catalog_item_consumer, group: group, item: catalog_item, service_account: service_account)
      end

      before do
        create(:ai_catalog_enabled_foundational_flow, namespace: group, catalog_item: catalog_item)
        group.namespace_settings.update!(duo_foundational_flows_enabled: true)
        allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
      end

      it 'calls SyncBatchFoundationalFlowsService for project batches' do
        expect(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService)
          .to receive(:new).at_least(:once).and_return(batch_sync_service)
        expect(batch_sync_service).to receive(:execute).at_least(:once)

        worker.perform(group.id, user.id, nil)
      end

      it 'checks availability once, for the root group' do
        expect(Gitlab::Llm::StageCheck).to receive(:available?).with(group, :foundational_flows).once.and_return(true)

        worker.perform(subgroup.id, user.id, nil)
      end

      it 'adds only the settings reads for each project' do
        control = ActiveRecord::QueryRecorder.new(skip_cached: false) { worker.perform(group.id, user.id, nil) }

        added_projects = create_list(:project, 2, group: subgroup)

        # Each of the three settings can look up a lock and an inherited value on the ancestor groups.
        expect { worker.perform(group.id, user.id, nil) }
          .not_to exceed_all_query_limit(control).with_threshold(6 * added_projects.size)
      end

      it 'does not call SyncFoundationalFlowsService for individual projects' do
        expect(Ai::Catalog::Flows::SyncFoundationalFlowsService)
          .to receive(:new).with(group, current_user: user).and_return(sync_service)
        expect(Ai::Catalog::Flows::SyncFoundationalFlowsService)
          .not_to receive(:new).with(kind_of(Project), any_args)

        worker.perform(group.id, user.id, nil)
      end

      context 'when the sync runs in short runs' do
        let_it_be(:more_projects) { create_list(:project, 2, group: subgroup) }

        let(:all_project_ids) { [project, subgroup_project, *more_projects].map(&:id) }
        let(:synced_project_ids) { [] }

        def saved_cursor
          Ai::Catalog::Flows::CascadeSyncProgress.new(group.id, user.id).saved_cursor
        end

        def run_out_of_time_after(passing_time_checks)
          allow(Gitlab::Metrics::RuntimeLimiter).to receive(:new).and_wrap_original do |original, *args|
            checks = 0
            original.call(*args).tap do |limiter|
              allow(limiter).to receive(:over_time?) { (checks += 1) > passing_time_checks }
            end
          end
        end

        before do
          stub_const("#{described_class}::BATCH_SIZE", 1)
          allow(described_class).to receive(:perform_async)
          allow(Ai::Catalog::Flows::SystemProvisioningAuthorization)
            .to receive(:disabled_by_settings?).and_return(false)
          allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
            synced_project_ids.concat(projects.map(&:id))
            batch_sync_service
          end
        end

        it 'syncs every project in one run when it has time, and keeps no cursor', :aggregate_failures do
          expect(described_class).not_to receive(:perform_async)

          worker.perform(group.id, user.id, nil)

          expect(synced_project_ids).to match_array(all_project_ids)
          expect(saved_cursor).to be_nil
        end

        it 'saves where it got to and queues the next run when it runs out of time', :aggregate_failures do
          run_out_of_time_after(1)

          expect(described_class).to receive(:perform_async).with(group.id, user.id) do
            # Saved first, so the run it queues resumes from there.
            expect(saved_cursor).to be_present
          end

          worker.perform(group.id, user.id, nil)

          expect(synced_project_ids.size).to eq(2)
          expect(saved_cursor).to be_present
        end

        it 'syncs every project across runs that each run out of time' do
          run_out_of_time_after(0)

          worker.perform(group.id, user.id, nil)
          10.times { saved_cursor ? described_class.new.perform(group.id, user.id, nil) : break }

          # A resumed walk can repeat the project it stopped on, which the sync treats as a no-op.
          expect(synced_project_ids.uniq).to match_array(all_project_ids)
          expect(saved_cursor).to be_nil
        end

        it 'seeds and syncs the group only when it starts from the first project', :aggregate_failures do
          run_out_of_time_after(0)
          worker.perform(group.id, user.id, nil)

          expect(Ai::Catalog::Flows::SeedFoundationalFlowsService).not_to receive(:new)
          expect(Ai::Catalog::Flows::SyncFoundationalFlowsService).not_to receive(:new)

          described_class.new.perform(group.id, user.id, nil)
        end

        it 'starts from the first project after a change starts a new generation', :aggregate_failures do
          run_out_of_time_after(0)
          worker.perform(group.id, user.id, nil)
          first_project_id = synced_project_ids.first

          described_class.perform_async_from_start(group.id, user.id)

          expect(Ai::Catalog::Flows::SyncFoundationalFlowsService).to receive(:new).and_return(sync_service)

          described_class.new.perform(group.id, user.id, nil)

          expect(synced_project_ids).to eq([first_project_id, first_project_id])
        end

        it 'starts from the first project when the saved cursor is no longer valid', :aggregate_failures do
          run_out_of_time_after(0)
          worker.perform(group.id, user.id, nil)
          first_project_id = synced_project_ids.first
          next_run = described_class.new

          allow(Gitlab::Database::NamespaceEachBatch).to receive(:resumable?).and_return(false)
          allow(next_run).to receive(:log_extra_metadata_on_done)

          next_run.perform(group.id, user.id, nil)

          expect(synced_project_ids).to eq([first_project_id, first_project_id])
          expect(next_run).to have_received(:log_extra_metadata_on_done).with(:short_runs_discarded_cursor, true)
        end

        it 'does not log a discarded cursor when it starts a new sync or resumes', :aggregate_failures do
          run_out_of_time_after(0)
          next_run = described_class.new
          [worker, next_run].each { |run| allow(run).to receive(:log_extra_metadata_on_done) }

          worker.perform(group.id, user.id, nil)
          next_run.perform(group.id, user.id, nil)

          [worker, next_run].each do |run|
            expect(run).not_to have_received(:log_extra_metadata_on_done).with(:short_runs_discarded_cursor, anything)
          end
        end

        it 'carries on in a new run when the project it resumed from is deleted during the run', :aggregate_failures do
          run_out_of_time_after(0)
          worker.perform(group.id, user.id, nil)
          resumed_from = saved_cursor[:current_id]

          run_out_of_time_after(100)
          deleted = false
          allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
            synced_project_ids.concat(projects.map(&:id))
            Namespace.id_in(resumed_from).delete_all unless deleted
            deleted = true
            batch_sync_service
          end

          expect(described_class).to receive(:perform_async).with(group.id, user.id)

          described_class.new.perform(group.id, user.id, nil)
          3.times { saved_cursor ? described_class.new.perform(group.id, user.id, nil) : break }

          expect(synced_project_ids.uniq).to match_array(all_project_ids)
          expect(saved_cursor).to be_nil
        end

        it 'resumes after a run that raised part way, without seeding or syncing the group', :aggregate_failures do
          batches = 0
          allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
            batches += 1
            raise ActiveRecord::QueryCanceled if batches == 2

            synced_project_ids.concat(projects.map(&:id))
            batch_sync_service
          end

          expect { worker.perform(group.id, user.id, nil) }.to raise_error(ActiveRecord::QueryCanceled)

          expect(Ai::Catalog::Flows::SeedFoundationalFlowsService).not_to receive(:new)
          expect(Ai::Catalog::Flows::SyncFoundationalFlowsService).not_to receive(:new)

          described_class.new.perform(group.id, user.id, nil)

          expect(synced_project_ids.uniq).to match_array(all_project_ids)
        end

        it 'walks to the end when each next run starts as soon as it is queued', :aggregate_failures do
          run_out_of_time_after(0)
          runs = 0
          allow(described_class).to receive(:perform_async) do |group_id, user_id|
            runs += 1
            next if runs > 10

            next_run = described_class.new
            next_run.jid = "next-run-#{runs}"
            next_run.perform(group_id, user_id, nil)
          end

          worker.perform(group.id, user.id, nil)

          expect(synced_project_ids.uniq).to match_array(all_project_ids)
          expect(saved_cursor).to be_nil
        end

        it 'finishes without queuing another run when it runs out of time on the last batch', :aggregate_failures do
          stub_const("#{described_class}::BATCH_SIZE", 100)
          run_out_of_time_after(0)

          expect(described_class).not_to receive(:perform_async)

          worker.perform(group.id, user.id, nil)

          expect(synced_project_ids).to match_array(all_project_ids)
          expect(saved_cursor).to be_nil
        end

        context 'when the group sync is rate limited' do
          let(:sync_failures) { [{ catalog_item_id: 1, reason: :rate_limited }] }
          let(:retry_lease_key) { "ai_catalog_cascade_sync_foundational_flows:rate_limited_retry:#{group.id}" }

          before do
            stub_exclusive_lease(retry_lease_key, timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
          end

          it 'syncs the group again after the retry delay, once for the whole walk', :aggregate_failures do
            run_out_of_time_after(0)
            allow(described_class).to receive(:perform_async)

            expect(described_class).to receive(:perform_in)
              .with(described_class::RATE_LIMITED_RETRY_DELAY, group.id, user.id).once

            worker.perform(group.id, user.id, nil)
            described_class.new.perform(group.id, user.id, nil)
          end

          context 'when a retry is already scheduled for the group' do
            before do
              stub_exclusive_lease_taken(retry_lease_key, timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
            end

            it 'does not schedule another retry' do
              expect(described_class).not_to receive(:perform_in)

              worker.perform(group.id, user.id, nil)
            end
          end

          context 'when the walk outlasts the retry delay' do
            let(:group_sync_succeeded) { ServiceResponse.success(payload: { successful_count: 1, failures: [] }) }

            def group_sync_due?
              Ai::Catalog::Flows::CascadeSyncProgress.new(group.id, user.id).group_sync_due?
            end

            before do
              run_out_of_time_after(0)
              worker.perform(group.id, user.id, nil)
              travel(described_class::RATE_LIMITED_RETRY_DELAY + 1.minute)
            end

            it 'syncs the group when it resumes, then walks from the first project', :aggregate_failures do
              first_project_id = synced_project_ids.first

              expect(sync_service).to receive(:execute).once.and_return(group_sync_succeeded)

              described_class.new.perform(group.id, user.id, nil)

              expect(synced_project_ids).to eq([first_project_id, first_project_id])
              expect(group_sync_due?).to be(false)
            end

            it 'walks from the first project after a run that synced the group stops before its first batch',
              :aggregate_failures do
              first_project_id = synced_project_ids.first
              allow(sync_service).to receive(:execute).and_return(group_sync_succeeded)
              allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new)
                .and_raise(ActiveRecord::QueryCanceled)

              expect { described_class.new.perform(group.id, user.id, nil) }.to raise_error(ActiveRecord::QueryCanceled)

              allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
                synced_project_ids.concat(projects.map(&:id))
                batch_sync_service
              end

              described_class.new.perform(group.id, user.id, nil)

              expect(synced_project_ids).to eq([first_project_id, first_project_id])
            end

            it 'carries on from the saved cursor while the group sync is still rate limited', :aggregate_failures do
              resumed_run = described_class.new

              expect(sync_service).to receive(:execute).once.and_return(sync_result)
              expect(resumed_run).to receive(:log_extra_metadata_on_done)
                .with(:short_runs, hash_including(resumed: true))

              resumed_run.perform(group.id, user.id, nil)

              expect(group_sync_due?).to be(false)
            end
          end

          it 'syncs the group when the first retry is due, after a change was throttled again', :aggregate_failures do
            group_sync_succeeded = ServiceResponse.success(payload: { successful_count: 1, failures: [] })
            run_out_of_time_after(0)
            worker.perform(group.id, user.id, nil)

            travel(30.minutes)
            described_class.perform_async_from_start(group.id, user.id)
            described_class.new.perform(group.id, user.id, nil)

            travel(described_class::RATE_LIMITED_RETRY_DELAY - 30.minutes + 1.minute)
            run_when_retry_is_due = described_class.new
            allow(run_when_retry_is_due).to receive(:log_extra_metadata_on_done)

            expect(sync_service).to receive(:execute).once.and_return(group_sync_succeeded)

            run_when_retry_is_due.perform(group.id, user.id, nil)

            expect(run_when_retry_is_due).to have_received(:log_extra_metadata_on_done)
              .with(:short_runs, hash_including(resumed: false))
          end

          it 'syncs the group when the first retry is due, after a success and another throttled sync',
            :aggregate_failures do
            group_sync_succeeded = ServiceResponse.success(payload: { successful_count: 1, failures: [] })
            run_out_of_time_after(0)
            worker.perform(group.id, user.id, nil)

            travel(10.minutes)
            allow(sync_service).to receive(:execute).and_return(group_sync_succeeded)
            described_class.perform_async_from_start(group.id, user.id)
            described_class.new.perform(group.id, user.id, nil)

            travel(10.minutes)
            allow(sync_service).to receive(:execute).and_return(sync_result)
            retry_lease = stub_exclusive_lease_taken(retry_lease_key,
              timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
            allow(retry_lease).to receive(:ttl).and_return(35.minutes.to_i)
            described_class.perform_async_from_start(group.id, user.id)
            described_class.new.perform(group.id, user.id, nil)

            travel(41.minutes)
            run_when_retry_is_due = described_class.new
            allow(run_when_retry_is_due).to receive(:log_extra_metadata_on_done)

            expect(sync_service).to receive(:execute).once.and_return(group_sync_succeeded)

            run_when_retry_is_due.perform(group.id, user.id, nil)

            expect(run_when_retry_is_due).to have_received(:log_extra_metadata_on_done)
              .with(:short_runs, hash_including(resumed: false))
          end

          it 'makes the group sync due when the retry that is already scheduled fires', :freeze_time,
            :aggregate_failures do
            retry_lease = stub_exclusive_lease_taken(retry_lease_key,
              timeout: described_class::RATE_LIMITED_RETRY_LEASE_TIMEOUT)
            allow(retry_lease).to receive(:ttl).and_return(35.minutes.to_i)
            progress = Ai::Catalog::Flows::CascadeSyncProgress.new(group.id, user.id)

            worker.perform(group.id, user.id, nil)

            travel(39.minutes)
            expect(progress.group_sync_due?).to be(false)

            travel(1.minute)
            expect(progress.group_sync_due?).to be(true)
          end

          it 'queues another run when the group sync falls due while the walk finishes', :aggregate_failures do
            run_out_of_time_after(0)
            worker.perform(group.id, user.id, nil)

            run_out_of_time_after(100)
            travelled = false
            allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
              travel(described_class::RATE_LIMITED_RETRY_DELAY + 1.minute) unless travelled
              travelled = true
              synced_project_ids.concat(projects.map(&:id))
              batch_sync_service
            end

            expect(described_class).to receive(:perform_async).with(group.id, user.id)

            described_class.new.perform(group.id, user.id, nil)

            expect(saved_cursor).to be_nil
          end
        end

        context 'when the group sync fails for another reason' do
          let(:sync_failures) { [{ catalog_item_id: 1, reason: :consumer_creation_failed }] }

          it 'does not schedule a retry' do
            expect(described_class).not_to receive(:perform_in)

            worker.perform(group.id, user.id, nil)
          end
        end

        context 'with the lease for each run' do
          let(:lease_key) { "ai_catalog_cascade_sync_foundational_flows:#{group.id}:#{user.id}:run" }

          def lease_held?
            Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute).exists?
          end

          it 'leaves without syncing when another run for the group and user holds the lease', :aggregate_failures do
            Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute).try_obtain

            expect(Ai::Catalog::Flows::SeedFoundationalFlowsService).not_to receive(:new)
            expect(described_class).not_to receive(:perform_async)

            worker.perform(group.id, user.id, nil)

            expect(synced_project_ids).to be_empty
          end

          it 'takes back the lease it held when Sidekiq runs the same job again' do
            Gitlab::ExclusiveLease.new(lease_key, uuid: 'same-job', timeout: 1.minute).try_obtain
            worker.jid = 'same-job'

            worker.perform(group.id, user.id, nil)

            expect(synced_project_ids).to match_array(all_project_ids)
          end

          it 'renews the lease after each batch and releases it at the end', :aggregate_failures do
            renewals = 0
            allow(Gitlab::ExclusiveLease).to receive(:new).and_call_original
            allow(Gitlab::ExclusiveLease).to receive(:new).with(lease_key, uuid: anything, timeout: 5.minutes.to_i)
              .and_wrap_original do |original, *args, **kwargs|
                original.call(*args, **kwargs).tap do |lease|
                  allow(lease).to receive(:renew).and_wrap_original { |renew| (renewals += 1) && renew.call }
                end
              end

            worker.perform(group.id, user.id, nil)

            expect(renewals).to be > 0
            expect(lease_held?).to be(false)
          end

          context 'when another run takes over the lease' do
            def take_over_lease
              Gitlab::Redis::SharedState.with do |redis|
                redis.set(Gitlab::ExclusiveLease.redis_shared_state_key(lease_key), 'another-run', ex: 1.minute.to_i)
              end
            end

            it 'stops after the batch without saving its cursor', :aggregate_failures do
              allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
                take_over_lease
                synced_project_ids.concat(projects.map(&:id))
                batch_sync_service
              end

              expect(described_class).to receive(:perform_async).with(group.id, user.id)

              worker.perform(group.id, user.id, nil)

              expect(synced_project_ids.size).to eq(1)
              expect(saved_cursor).to be_nil
              expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to eq('another-run')
            end

            it 'stops before the first batch when it lost the lease during the group sync', :aggregate_failures do
              allow(sync_service).to receive(:execute) do
                take_over_lease
                sync_result
              end

              expect(described_class).to receive(:perform_async).with(group.id, user.id)

              worker.perform(group.id, user.id, nil)

              expect(synced_project_ids).to be_empty
              expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to eq('another-run')
            end
          end

          it 'releases the lease when the run raises' do
            allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new)
              .and_raise(ActiveRecord::QueryCanceled)

            expect { worker.perform(group.id, user.id, nil) }.to raise_error(ActiveRecord::QueryCanceled)
            expect(lease_held?).to be(false)
          end

          it 'queues another run when a change arrives while it runs to the end' do
            allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new) do |projects, **|
              described_class.perform_async_from_start(group.id, user.id) if synced_project_ids.empty?
              synced_project_ids.concat(projects.map(&:id))
              batch_sync_service
            end

            expect(described_class).to receive(:perform_async).with(group.id, user.id)

            worker.perform(group.id, user.id, nil)
          end
        end

        it 'logs whether it resumed and finished' do
          expect(worker).to receive(:log_extra_metadata_on_done)
            .with(:short_runs, { resumed: false, batches: all_project_ids.size, finished: true, lost_lease: false })

          worker.perform(group.id, user.id, nil)
        end

        context 'when the cascade_sync_foundational_flows_in_short_runs flag is disabled' do
          before do
            stub_feature_flags(cascade_sync_foundational_flows_in_short_runs: false)
          end

          it 'syncs every project in one run and keeps no progress', :aggregate_failures do
            expect(Gitlab::Metrics::RuntimeLimiter).not_to receive(:new)
            expect(Ai::Catalog::Flows::CascadeSyncProgress).not_to receive(:new)

            worker.perform(group.id, user.id, nil)

            expect(synced_project_ids).to match_array(all_project_ids)
          end
        end
      end

      context 'when cascading from a subgroup' do
        before do
          subgroup.namespace_settings.update!(duo_foundational_flows_enabled: true)
          subgroup_project.project_setting.update!(duo_foundational_flows_enabled: true)
        end

        it 'uses parent consumers from the root ancestor' do
          expect(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService)
            .to receive(:new).with(
              include(subgroup_project),
              parent_consumers: { catalog_item.id => parent_consumer },
              catalog_items: kind_of(Hash),
              flow_triggers_by_item: kind_of(Hash),
              current_user: user
            ).and_return(batch_sync_service)
          expect(batch_sync_service).to receive(:execute)

          worker.perform(subgroup.id, user.id, nil)
        end
      end

      context 'when foundational flows are disabled on a project' do
        let_it_be(:project_consumer) do
          create(:ai_catalog_item_consumer, project: project, item: catalog_item,
            parent_item_consumer: parent_consumer)
        end

        before do
          project.reload.project_setting.update!(duo_foundational_flows_enabled: false)
        end

        it 'removes foundational flow consumers from the disabled project' do
          expect { worker.perform(group.id, user.id, nil) }
            .to change { Ai::Catalog::ItemConsumer.where(project: project).count }.from(1).to(0)
        end

        it 'does not pass the disabled project to SyncBatchFoundationalFlowsService' do
          expect(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService)
            .to receive(:new).with(exclude(project), any_args).at_least(:once).and_return(batch_sync_service)

          worker.perform(group.id, user.id, nil)
        end
      end

      context 'when foundational flows are unavailable' do
        let_it_be(:project_consumer) do
          create(:ai_catalog_item_consumer, project: project, item: catalog_item,
            parent_item_consumer: parent_consumer)
        end

        before do
          project.reload.project_setting.update!(duo_foundational_flows_enabled: true)
          allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(false)
        end

        it 'neither syncs nor removes the project' do
          expect(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService)
            .to receive(:new).with(exclude(project), any_args).at_least(:once).and_return(batch_sync_service)

          expect { worker.perform(group.id, user.id, nil) }
            .not_to change { Ai::Catalog::ItemConsumer.where(project: project).count }
        end
      end
    end

    # Runs the real batch sync and removal, without stubs.
    context 'with subgroups that have different Duo and foundational flows settings' do
      let_it_be(:root, freeze: false) { create(:group) }
      let_it_be(:catalog_item) do
        create(:ai_catalog_item, :flow, :with_foundational_flow_reference, organization: root.organization)
      end

      let_it_be(:service_account) { create(:user, :service_account, provisioned_by_group: root) }
      let_it_be(:parent_consumer) do
        create(:ai_catalog_item_consumer, group: root, item: catalog_item, service_account: service_account)
      end

      let_it_be(:duo_off_flows_off, freeze: false) { create(:project, group: create(:group, parent: root)) }
      let_it_be(:duo_off_flows_on, freeze: false) { create(:project, group: create(:group, parent: root)) }
      let_it_be(:duo_on_flows_off, freeze: false) { create(:project, group: create(:group, parent: root)) }
      let_it_be(:duo_on_flows_on, freeze: false) { create(:project, group: create(:group, parent: root)) }
      let_it_be(:duo_locked_off_flows_on, freeze: false) { create(:project, group: create(:group, parent: root)) }
      let_it_be(:flow_execution_off, freeze: false) { create(:project, group: create(:group, parent: root)) }

      let(:service_account_project_ids) { ProjectMember.where(user_id: service_account.id).pluck(:source_id) }
      let(:consumer_project_ids) { Ai::Catalog::ItemConsumer.where(parent_item_consumer: parent_consumer).pluck(:project_id) }

      before do
        allow(sync_service).to receive(:execute).and_return(sync_result)
        allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
        allow(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).to receive(:new).and_call_original

        create(:ai_catalog_enabled_foundational_flow, namespace: root, catalog_item: catalog_item)
        root.namespace_settings.update!(duo_foundational_flows_enabled: true)

        configure(duo_off_flows_off, duo: false, flows: false)
        configure(duo_off_flows_on, duo: false, flows: true)
        configure(duo_on_flows_off, duo: true, flows: false)
        configure(duo_on_flows_on, duo: true, flows: true)
        configure(duo_locked_off_flows_on, duo: true, flows: true)
        duo_locked_off_flows_on.group.reload.namespace_settings.update!(duo_features_enabled: false,
          lock_duo_features_enabled: true)
        configure(flow_execution_off, duo: true, flows: true)
        flow_execution_off.project_setting.update!(duo_remote_flows_enabled: false)
      end

      def configure(project, duo:, flows:)
        project.reload.project_setting.update!(duo_features_enabled: duo, duo_foundational_flows_enabled: flows)
      end

      it 'only adds the service account and consumer to the project with every setting on' do
        worker.perform(root.id, user.id, nil)

        expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id)
        expect(consumer_project_ids).to contain_exactly(duo_on_flows_on.id)
      end

      context 'when the cascade_sync_foundational_flows_in_short_runs flag is disabled' do
        before do
          stub_feature_flags(cascade_sync_foundational_flows_in_short_runs: false)
        end

        it 'only adds the service account and consumer to the project with every setting on' do
          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id)
          expect(consumer_project_ids).to contain_exactly(duo_on_flows_on.id)
        end
      end

      context 'when projects that are not allowed foundational flows already have them' do
        before do
          [duo_off_flows_off, duo_off_flows_on, duo_on_flows_off, duo_locked_off_flows_on,
            flow_execution_off].each do |project|
            create(:ai_catalog_item_consumer, project: project, item: catalog_item,
              parent_item_consumer: parent_consumer)
            project.add_developer(service_account)
          end
        end

        it 'removes their consumers and service account memberships' do
          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id)
          expect(consumer_project_ids).to contain_exactly(duo_on_flows_on.id)
        end

        it "looks up the root group's service accounts once across batches", :aggregate_failures do
          stub_const("#{described_class}::BATCH_SIZE", 2)

          expect(Ai::Catalog::ItemConsumer)
            .to receive(:group_consumer_service_account_ids).with(root, anything).once.and_call_original
          expect(Ai::Catalog::Flows::RemoveProjectFoundationalFlowsService)
            .to receive(:new).at_least(:twice).and_call_original

          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id)
        end

        it 'keeps memberships that another consumer still needs' do
          allow(Ai::Catalog::ItemConsumer).to receive(:project_ids_needing_service_account)
            .and_wrap_original do |m, service_account_id, project_ids|
              needed = m.call(service_account_id, project_ids)
              service_account_id == service_account.id ? needed | ([duo_off_flows_on.id] & project_ids) : needed
            end

          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id, duo_off_flows_on.id)
        end

        shared_examples 'removes from disabled projects without adding' do
          it 'removes their consumers and memberships, and adds nothing', :aggregate_failures do
            expect(Ai::Catalog::Flows::SyncBatchFoundationalFlowsService).not_to receive(:new)

            worker.perform(root.id, user_id, nil)

            expect(service_account_project_ids).to be_empty
            expect(consumer_project_ids).to be_empty
          end
        end

        context 'without a user' do
          let(:user_id) { nil }

          it_behaves_like 'removes from disabled projects without adding'
        end

        context 'when the user no longer exists' do
          let(:user_id) { non_existing_record_id }

          it_behaves_like 'removes from disabled projects without adding'
        end
      end

      context 'when a disabled project has a membership but no consumer' do
        before_all do
          duo_off_flows_on.add_developer(service_account)
        end

        it 'removes the membership' do
          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id)
        end
      end

      context 'when Duo is turned back on for a project' do
        it 'adds the service account and consumer on the next sync' do
          worker.perform(root.id, user.id, nil)
          configure(duo_off_flows_on, duo: true, flows: true)

          worker.perform(root.id, user.id, nil)

          expect(service_account_project_ids).to contain_exactly(duo_on_flows_on.id, duo_off_flows_on.id)
        end
      end
    end
  end

  describe 'worker attributes' do
    it 'has the correct feature category' do
      expect(described_class.get_feature_category).to eq(:ai_abstraction_layer)
    end

    it 'has the correct urgency' do
      expect(described_class.get_urgency).to eq(:low)
    end

    it 'is idempotent' do
      expect(described_class.idempotent?).to be(true)
    end

    it 'has external dependencies' do
      expect(described_class.worker_has_external_dependencies?).to be(true)
    end

    it 'has a concurrency limit' do
      expect(described_class.get_concurrency_limit).to eq(10)
    end

    it 'deduplicates until executed and reschedules once' do
      expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
      expect(described_class.get_deduplication_options).to include(if_deduplicated: :reschedule_once)
    end
  end

  describe '.perform_async_from_start' do
    it 'starts a new generation, then queues the sync' do
      progress = Ai::Catalog::Flows::CascadeSyncProgress
      progress.new(group.id, user.id).commit({ current_id: group.id, depth: [group.id] })

      expect(described_class).to receive(:perform_async).with(group.id, user.id, ['code_review/v1']) do
        # Started first, so the job can't resume from the cursor saved before the change.
        expect(progress.new(group.id, user.id).saved_cursor).to be_nil
        'jid'
      end

      expect(described_class.perform_async_from_start(group.id, user.id, ['code_review/v1'])).to eq('jid')
    end
  end

  describe '.idempotency_arguments' do
    it 'ignores the flow references' do
      expect(described_class.idempotency_arguments([group.id, user.id, ['code_review/v1']]))
        .to eq(described_class.idempotency_arguments([group.id, user.id, nil]))
    end

    it 'keeps the group and user in the key' do
      key = described_class.idempotency_arguments([group.id, user.id, nil])

      expect(key).to eq([group.id, user.id])
      expect(described_class.idempotency_arguments([subgroup.id, user.id, nil])).not_to eq(key)
      expect(described_class.idempotency_arguments([group.id, nil, nil])).not_to eq(key)
    end
  end
end
