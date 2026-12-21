# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::Tools::Resolutions::RepairObjectPoolChains, :geo, feature_category: :geo_replication do
  include EE::GeoHelpers

  let(:error_type) { Geo::Errors::ErrorType.find_by(name: 'nesting_too_deep') }
  let(:failure) do
    'fetch remote: "error: /repositories/@pools/aa/bb/cc.git/objects: ' \
      'ignoring alternate object stores, nesting too deep'
  end

  subject(:resolution) { described_class.new(error_type) }

  before do
    allow(Geo::BulkRegistryResyncService).to receive(:new).and_return(
      instance_double(Geo::BulkRegistryResyncService, async_execute: nil)
    )
  end

  def linked_path(raw_repository)
    raw_repository.object_pool&.repository&.relative_path
  end

  def stub_repository(relative_path, method)
    allow(Gitlab::Git::Repository).to receive(:new).and_wrap_original do |original, *args, **kwargs|
      original.call(*args, **kwargs).tap do |repository|
        yield allow(repository).to(receive(method)) if repository.relative_path == relative_path
      end
    end
  end

  describe '#affected_count' do
    it 'counts failed project repository registries whose failure matches the pattern' do
      create(:geo_project_repository_registry, :failed, last_sync_failure: failure)
      create(:geo_project_repository_registry, :failed, last_sync_failure: 'some other failure')
      create(:geo_project_repository_registry, :synced)

      expect(resolution.affected_count).to eq(1)
    end
  end

  describe '#dry_run_message' do
    it 'warns about the extra disk use' do
      expect(resolution.dry_run_message('3')).to include(
        'Dry run: 3 repositories fail with this error',
        'expect extra disk use on the secondary'
      )
    end
  end

  context 'when the error type has no match pattern' do
    before do
      allow(error_type).to receive(:match_pattern).and_return('')
      create(:geo_project_repository_registry, :failed, last_sync_failure: failure)
    end

    it 'counts, plans and changes nothing', :aggregate_failures do
      expect(Geo::BulkRegistryResyncService).not_to receive(:new)

      expect(resolution.affected_count).to eq(0)
      expect(resolution.sample).to be_empty
      expect(resolution.apply).to eq(0)
    end
  end

  context 'when pool_b borrows from pool_a and project_b, a member of pool_b, borrows from pool_a', :skip_gitaly_mvcc do
    let!(:pool_a) { create(:pool_repository, :ready) }
    let!(:pool_b) { create(:pool_repository, :ready) }
    let(:project_b) { pool_b.source_project }

    before do
      stub_secondary_node

      pool_a.object_pool.link(pool_b.object_pool.repository)
      pool_a.object_pool.link(project_b.repository.raw)

      create(:geo_project_repository_registry, :failed, project: project_b, last_sync_failure: failure)
    end

    context 'with a chain that has no failing repository' do
      let!(:pool_c) { create(:pool_repository, :ready) }
      let!(:pool_d) { create(:pool_repository, :ready) }

      before do
        pool_c.object_pool.link(pool_d.object_pool.repository)
      end

      it 'leaves that chain alone', :aggregate_failures do
        expect(resolution.sample).not_to include(a_string_including("pools #{pool_d.id} "))

        resolution.apply

        expect(linked_path(pool_d.object_pool.repository)).to eq("#{pool_c.disk_path}.git")
      end
    end

    context 'when the oldest pool has no PoolRepository row' do
      before do
        PoolRepository.where(id: pool_a.id).delete_all
      end

      it 'treats it as the end of the chain and repairs the pools below it', :aggregate_failures do
        expect(resolution.sample).to include(
          "Pass 1: disconnect pools #{pool_b.id} from the pool they borrow from",
          "Project #{project_b.id}: relink from pool unknown to pool #{pool_b.id}"
        )

        expect(resolution.apply).to eq(2)
        expect(linked_path(pool_b.object_pool.repository)).to be_nil
        expect(linked_path(project_b.repository.raw)).to eq("#{pool_b.disk_path}.git")
        expect(project_b.repository.raw.fsck).to be_nil
      end
    end

    context 'when the chain ends at an unknown repository that borrows from another one' do
      let!(:pool_z) { create(:pool_repository, :ready) }

      before do
        pool_z.object_pool.link(pool_a.object_pool.repository)
        PoolRepository.where(id: pool_a.id).delete_all
      end

      it 'changes nothing and says that re-running will not help', :aggregate_failures do
        expect(Geo::BulkRegistryResyncService).not_to receive(:new)

        count = resolution.apply

        expect(count).to eq(0)
        expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
        expect(resolution.summary(count)).to include(
          "Pools #{pool_b.id} are on a chain that ends at #{pool_a.disk_path}.git",
          'Re-running the task will not repair them.'
        )
      end

      context 'when that repository cannot be read' do
        before do
          stub_repository("#{pool_a.disk_path}.git", :exists?) do |stub|
            stub.and_raise(Gitlab::Git::CommandError, 'boom')
          end
        end

        it 'leaves the chain alone and says so', :aggregate_failures do
          expect(resolution.sample).to include(
            "#{pool_a.disk_path}.git is not a known pool and could not be read; left alone"
          )

          count = resolution.apply

          expect(count).to eq(0)
          expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
          expect(resolution.summary(count)).to include("Pools #{pool_b.id} still borrow from another pool")
          expect(resolution.summary(count)).not_to include('will not repair')
        end
      end
    end

    context 'with a failing repository that has no pool in Rails' do
      let!(:project_c) { create(:project, :repository) }

      before do
        pool_a.object_pool.link(project_c.repository.raw)
        create(:geo_project_repository_registry, :failed, project: project_c, last_sync_failure: failure)
      end

      it 'disconnects it from the pool it borrows from', :aggregate_failures do
        expect(resolution.sample).to include("Project #{project_c.id}: disconnect from pool #{pool_a.id}")

        expect(resolution.apply).to eq(3)
        expect(linked_path(project_c.repository.raw)).to be_nil
        expect(project_c.repository.raw.fsck).to be_nil
      end

      it 'reads the failing repositories in slices of BATCH_SIZE', :aggregate_failures do
        stub_const("#{described_class}::BATCH_SIZE", 1)
        expect(Project).to receive(:id_in).twice.and_call_original

        expect(resolution.apply).to eq(3)
        expect(linked_path(project_b.repository.raw)).to eq("#{pool_b.disk_path}.git")
        expect(linked_path(project_c.repository.raw)).to be_nil
      end

      context 'when the repository still has alternates after the disconnect' do
        before do
          stub_repository("#{project_c.disk_path}.git", :disconnect_alternates) { |stub| stub.and_return(nil) }
        end

        it 'names the project as not relinked' do
          count = resolution.apply

          expect(resolution.summary(count)).to include("Could not relink projects #{project_c.id}.")
        end
      end
    end

    context 'when the failing repository cannot be read' do
      before do
        stub_repository("#{project_b.disk_path}.git", :object_pool) do |stub|
          stub.and_raise(Gitlab::Git::CommandError, 'boom')
        end
      end

      it 'leaves it alone and says so in the summary', :aggregate_failures do
        expect(Geo::BulkRegistryResyncService).not_to receive(:new)

        count = resolution.apply

        expect(count).to eq(0)
        expect(resolution.summary(count)).to include("Project #{project_b.id} could not be read")
      end
    end

    context 'when a pool on the chain cannot be read' do
      before do
        stub_repository("#{pool_a.disk_path}.git", :object_pool) do |stub|
          stub.and_raise(Gitlab::Git::CommandError, 'boom')
        end
      end

      it 'leaves the chain for a later run', :aggregate_failures do
        expect(Geo::BulkRegistryResyncService).not_to receive(:new)

        count = resolution.apply

        expect(count).to eq(0)
        expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
        expect(resolution.summary(count)).to include(
          "Pools #{pool_b.id} still borrow from another pool",
          "#{pool_a.disk_path}.git could not be read"
        )
        expect(resolution.summary(count)).not_to include('will not repair')
      end
    end

    context 'when the own pool of the failing repository cannot be read' do
      before do
        stub_repository("#{pool_b.disk_path}.git", :object_pool) do |stub|
          stub.and_raise(Gitlab::Git::CommandError, 'boom')
        end
      end

      it 'does not relink the repository', :aggregate_failures do
        expect(Geo::BulkRegistryResyncService).not_to receive(:new)

        count = resolution.apply

        expect(count).to eq(0)
        expect(linked_path(project_b.repository.raw)).to eq("#{pool_a.disk_path}.git")
        expect(resolution.summary(count)).to include("#{pool_b.disk_path}.git could not be read")
      end
    end

    context 'when the chain passes another pool before an unknown repository that borrows from another one' do
      let!(:pool_x) { create(:pool_repository, :ready) }
      let!(:pool_z) { create(:pool_repository, :ready) }

      before do
        pool_x.object_pool.link(pool_a.object_pool.repository)
        pool_z.object_pool.link(pool_x.object_pool.repository)
        PoolRepository.where(id: pool_x.id).delete_all
      end

      it 'names the pools above that repository and changes nothing', :aggregate_failures do
        expect(Geo::BulkRegistryResyncService).not_to receive(:new)

        count = resolution.apply

        expect(count).to eq(0)
        expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
        expect(resolution.summary(count)).to include(
          "Pools #{pool_a.id}, #{pool_b.id} are on a chain that ends at #{pool_x.disk_path}.git",
          'Re-running the task will not repair them.'
        )
        expect(resolution.summary(count)).not_to include('still borrow from another pool')
      end
    end

    context 'when a pool disconnect fails and the relinks exceed the limit' do
      let!(:pool_z) { create(:pool_repository, :ready) }
      let!(:project_c) { create(:project, :repository) }
      let!(:project_d) { create(:project, :repository) }

      before do
        pool_z.object_pool.link(pool_a.object_pool.repository)
        [project_c, project_d].each do |project|
          pool_z.object_pool.link(project.repository.raw)
          create(:geo_project_repository_registry, :failed, project: project, last_sync_failure: failure)
        end
        stub_repository("#{pool_a.disk_path}.git", :disconnect_alternates) do |stub|
          stub.and_raise(Gitlab::Git::CommandError, 'boom')
        end
      end

      it 'blames the failed disconnect, not LIMIT, for the pools still chained', :aggregate_failures do
        count = resolution.apply(limit: 1)
        summary = resolution.summary(count)

        expect(count).to eq(1)
        expect(summary).to include(
          'LIMIT was reached, so the failed registries stay failed',
          "Could not disconnect pools #{pool_a.id}.",
          "Pools #{pool_b.id} still borrow from another pool, so the repositories below them will fail again."
        )
        expect(summary).not_to include('still borrow from another pool because LIMIT was reached')
      end
    end

    context 'when the failing repository already borrows from its own pool' do
      before do
        project_b.repository.raw.disconnect_alternates
        pool_b.object_pool.link(project_b.repository.raw)
      end

      it 'disconnects the pool and leaves the repository linked to it', :aggregate_failures do
        expect(resolution.sample).to eq(["Pass 1: disconnect pools #{pool_b.id} from the pool they borrow from"])

        expect(resolution.apply).to eq(1)
        expect(linked_path(pool_b.object_pool.repository)).to be_nil
        expect(linked_path(project_b.repository.raw)).to eq("#{pool_b.disk_path}.git")
        expect(project_b.repository.raw.fsck).to be_nil
      end
    end

    context 'when the own pool of the failing repository is on another shard' do
      before do
        allow_next_found_instance_of(Project) do |project|
          allow(project).to receive(:repository).and_wrap_original do |original|
            original.call.tap do |repository|
              next unless project.id == project_b.id

              repository.raw
              allow(repository).to receive(:shard).and_return('other_shard')
            end
          end
        end
      end

      it 'disconnects the pool but does not relink the repository' do
        expect(resolution.sample).to eq(["Pass 1: disconnect pools #{pool_b.id} from the pool they borrow from"])
      end
    end

    describe '#sample' do
      it 'lists the pool to disconnect and the member to relink' do
        expect(resolution.sample).to contain_exactly(
          "Pass 1: disconnect pools #{pool_b.id} from the pool they borrow from",
          "Project #{project_b.id}: relink from pool #{pool_a.id} to pool #{pool_b.id}"
        )
      end

      it 'changes nothing' do
        resolution.sample

        expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
      end

      context 'when the chain is three pools deep' do
        let!(:pool_z) { create(:pool_repository, :ready) }

        before do
          pool_z.object_pool.link(pool_a.object_pool.repository)
        end

        it 'disconnects the oldest pool first' do
          expect(resolution.sample).to eq([
            "Pass 1: disconnect pools #{pool_a.id} from the pool they borrow from",
            "Pass 2: disconnect pools #{pool_b.id} from the pool they borrow from",
            "Project #{project_b.id}: relink from pool #{pool_a.id} to pool #{pool_b.id}"
          ])
        end
      end
    end

    describe '#apply' do
      it 'unchains the pool, relinks the member and resyncs the failed registry', :aggregate_failures do
        service = instance_double(Geo::BulkRegistryResyncService, async_execute: nil)
        expect(Geo::BulkRegistryResyncService)
          .to receive(:new).with('Geo::ProjectRepositoryRegistry', ids: kind_of(Array)).and_return(service)

        expect(resolution.apply).to eq(2)

        expect(linked_path(pool_b.object_pool.repository)).to be_nil
        expect(linked_path(project_b.repository.raw)).to eq("#{pool_b.disk_path}.git")
        expect(project_b.repository.raw.fsck).to be_nil
      end

      it 'reports what changed' do
        count = resolution.apply

        expect(resolution.summary(count)).to eq(
          'Disconnected or relinked 2 pools and repositories, and reset the failed registries to pending for resync.'
        )
      end

      context 'when the limit stops the pool disconnects' do
        it 'leaves the repository under its chained pool and resyncs nothing', :aggregate_failures do
          expect(Geo::BulkRegistryResyncService).not_to receive(:new)

          count = resolution.apply(limit: 0)

          expect(count).to eq(0)
          expect(linked_path(pool_b.object_pool.repository)).to eq("#{pool_a.disk_path}.git")
          expect(linked_path(project_b.repository.raw)).to eq("#{pool_a.disk_path}.git")
          expect(resolution.summary(count)).to include(
            'Nothing was changed',
            "Pools #{pool_b.id} still borrow from another pool because LIMIT was reached"
          )
        end
      end

      context 'when the limit covers the pool disconnects only' do
        it 'counts relinks against the same limit and keeps the registries failed', :aggregate_failures do
          expect(Geo::BulkRegistryResyncService).not_to receive(:new)

          count = resolution.apply(limit: 1)

          expect(count).to eq(1)
          expect(linked_path(pool_b.object_pool.repository)).to be_nil
          expect(linked_path(project_b.repository.raw)).to eq("#{pool_a.disk_path}.git")
          expect(resolution.summary(count)).to include('LIMIT was reached, so the failed registries stay failed')
        end
      end

      context 'when the limit covers the whole repair' do
        it 'resyncs the failed registries', :aggregate_failures do
          expect(Geo::BulkRegistryResyncService).to receive(:new).once.and_return(
            instance_double(Geo::BulkRegistryResyncService, async_execute: nil)
          )

          count = resolution.apply(limit: 2)

          expect(count).to eq(2)
          expect(resolution.summary(count)).to include('reset the failed registries to pending for resync')
        end
      end

      context 'when the chain is three pools deep' do
        let!(:pool_z) { create(:pool_repository, :ready) }

        before do
          pool_z.object_pool.link(pool_a.object_pool.repository)
        end

        it 'disconnects the oldest pool first, then the pool below it', :aggregate_failures do
          expect(resolution.apply).to eq(3)
          expect(linked_path(pool_a.object_pool.repository)).to be_nil
          expect(linked_path(pool_b.object_pool.repository)).to be_nil
          expect(linked_path(project_b.repository.raw)).to eq("#{pool_b.disk_path}.git")
          expect(project_b.repository.raw.fsck).to be_nil
        end
      end

      context 'when Gitaly fails to disconnect the pool' do
        before do
          stub_repository("#{pool_b.disk_path}.git", :disconnect_alternates) do |stub|
            stub.and_raise(Gitlab::Git::CommandError, 'boom')
          end
        end

        it 'leaves the chain alone and names the pool', :aggregate_failures do
          expect(Geo::BulkRegistryResyncService).not_to receive(:new)

          count = resolution.apply

          expect(count).to eq(0)
          expect(linked_path(project_b.repository.raw)).to eq("#{pool_a.disk_path}.git")
          expect(resolution.summary(count)).to include("Could not disconnect pools #{pool_b.id}.")
        end
      end

      context 'when the pool still has alternates after the disconnect' do
        before do
          stub_repository("#{pool_b.disk_path}.git", :disconnect_alternates) { |stub| stub.and_return(nil) }
        end

        it 'counts the pool as failed' do
          count = resolution.apply

          expect(resolution.summary(count)).to include("Could not disconnect pools #{pool_b.id}.")
        end
      end

      context 'when the relink fails' do
        before do
          stub_repository("#{project_b.disk_path}.git", :disconnect_alternates) do |stub|
            stub.and_raise(Gitlab::Git::CommandError, 'boom')
          end
        end

        it 'disconnects the pool and names the project', :aggregate_failures do
          count = resolution.apply

          expect(count).to eq(1)
          expect(resolution.summary(count)).to include("Could not relink projects #{project_b.id}.")
        end
      end

      context 'when the pool of the project is missing on this site' do
        before do
          pool_b.object_pool.repository.remove
        end

        it 'disconnects the project without linking it', :aggregate_failures do
          expect(resolution.sample).to include(
            "Project #{project_b.id}: disconnect from pool #{pool_a.id}; its pool #{pool_b.id} is missing " \
              'on this site, so it will hold all its objects'
          )

          count = resolution.apply

          expect(count).to eq(1)
          expect(linked_path(project_b.repository.raw)).to be_nil
          expect(resolution.summary(count)).to include("Projects #{project_b.id} were disconnected")
        end
      end

      context 'when nothing on the chain needs a change' do
        before do
          Geo::ProjectRepositoryRegistry.where(project_id: project_b.id).delete_all
          create(:geo_project_repository_registry, :failed, project: pool_a.source_project, last_sync_failure: failure)
        end

        it 'resyncs nothing and says so', :aggregate_failures do
          expect(Geo::BulkRegistryResyncService).not_to receive(:new)

          count = resolution.apply

          expect(count).to eq(0)
          expect(resolution.summary(count)).to start_with('Nothing was changed')
        end
      end
    end
  end
end
