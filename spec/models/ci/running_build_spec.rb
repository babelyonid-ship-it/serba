# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::RunningBuild, feature_category: :continuous_integration do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:pipeline) { create(:ci_pipeline, project: project) }

  let(:runner) { create(:ci_runner, :instance_type) }
  let(:build) { create(:ci_build, :running, runner: runner, pipeline: pipeline) }

  describe 'associations' do
    it 'belongs to a build through composite keys' do
      is_expected.to belong_to(:build).class_name('Ci::Build')
        .with_query_constraints([:build_id, :partition_id]).with_primary_key([:id, :partition_id])
    end
  end

  describe '.upsert_build!' do
    subject(:upsert_build) { described_class.upsert_build!(build) }

    context 'another pending entry does not exist' do
      it 'creates a new pending entry' do
        expect(upsert_build.rows.dig(0, 0)).to eq build.id
        expect(build.reload.runtime_metadata).to be_present
      end
    end

    context 'when another queuing entry exists for given build' do
      before do
        create(:ci_running_build, build: build, project: project, runner: runner)
      end

      it 'returns a build id as a result' do
        expect(upsert_build.rows.dig(0, 0)).to eq build.id
      end
    end

    context 'when build has been picked by a group runner' do
      let_it_be(:runner) { create(:ci_runner, :group, groups: [group]) }

      it 'returns a build id as a result' do
        expect(upsert_build.rows.dig(0, 0)).to eq build.id
      end

      it 'upserts a running build with a runner_owner_namespace_xid' do
        upsert_build

        expect(described_class.find_by_build_id(build.id).runner_owner_namespace_xid).to eq group.id
      end
    end

    context 'when build has been picked by a project runner' do
      let_it_be(:runner) { create(:ci_runner, :project, projects: [project]) }

      it 'returns a build id as a result' do
        expect(upsert_build.rows.dig(0, 0)).to eq build.id
      end
    end

    context 'when build has not been picked by a runner yet' do
      let(:build) { build_stubbed(:ci_build, pipeline: pipeline) }

      it 'raises an error' do
        expect { upsert_build }.to raise_error(ArgumentError, 'build has not been picked by a runner')
      end
    end
  end

  describe '.delete_stale' do
    include Ci::PartitioningHelpers

    let!(:running_entry) { create_entry(:running, pipeline) }
    let!(:stale_entry) { create_entry(:success, pipeline) }
    let!(:other_partition_entries) do
      stub_current_partition_id(ci_testing_partition_id)
      other_partition_pipeline = create(:ci_pipeline, project: project)

      {
        running: create_entry(:running, other_partition_pipeline),
        stale: create_entry(:canceled, other_partition_pipeline)
      }
    end

    def create_entry(status, pipeline)
      build = create(:ci_build, status, pipeline: pipeline, runner: runner)

      create(:ci_running_build, build: build, project: project, runner: runner)
    end

    it 'deletes the entries whose build is not running in every partition, and returns how many',
      :aggregate_failures do
      expect(described_class.delete_stale).to eq(2)
      expect(described_class.all).to contain_exactly(running_entry, other_partition_entries[:running])
    end

    context 'when called on a narrowed relation' do
      let!(:same_partition_stale_entry) { create_entry(:failed, pipeline) }

      it 'deletes only the entries in the relation' do
        described_class.id_in(stale_entry).delete_stale

        expect(described_class.all).to contain_exactly(
          running_entry, same_partition_stale_entry, other_partition_entries[:running], other_partition_entries[:stale]
        )
      end
    end
  end

  describe 'partitioning' do
    include Ci::PartitioningHelpers

    before do
      stub_current_partition_id(ci_testing_partition_id)
    end

    let(:new_pipeline) { create(:ci_pipeline, project: pipeline.project) }
    let(:new_build) { create(:ci_build, :running, pipeline: new_pipeline, runner: runner) }

    it 'assigns the same partition id as the one that build has', :aggregate_failures do
      expect(new_build.partition_id).to eq ci_testing_partition_id

      described_class.upsert_build!(build)
      described_class.upsert_build!(new_build)

      expect(build.reload.runtime_metadata.partition_id).to eq pipeline.partition_id
      expect(new_build.reload.runtime_metadata.partition_id).to eq ci_testing_partition_id
    end
  end
end
