# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Cleanup::OrphanJobArtifactFilesBatch, feature_category: :job_artifacts do
  include ::EE::GeoHelpers

  let(:batch_size) { 10 }
  let(:dry_run) { true }

  subject(:batch) { described_class.new(batch_size: batch_size, dry_run: dry_run) }

  context 'with Geo secondary' do
    let!(:orphan_registry_1) { create(:geo_job_artifact_registry, :orphan) }
    let!(:orphan_registry_2) { create(:geo_job_artifact_registry, :orphan) }

    before do
      stub_secondary_node

      batch << "/tmp/foo/bar/#{orphan_registry_1.artifact_id}"
      batch << "/tmp/foo/bar/#{orphan_registry_2.artifact_id}"
    end

    context 'without dry run' do
      let(:dry_run) { false }

      it 'deletes registries for the found artifacts' do
        expect { batch.clean! }.to change { Geo::JobArtifactRegistry.count }.by(-2)
        expect(batch.geo_registries_count).to eq(2)
      end
    end

    context 'with dry run' do
      it 'does not remove registries' do
        create(:geo_job_artifact_registry)
        create(:geo_job_artifact_registry, :orphan)

        expect { batch.clean! }.not_to change { Geo::JobArtifactRegistry.count }
        expect(batch.geo_registries_count).to eq(2)
      end
    end
  end
end
