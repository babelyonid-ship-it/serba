# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Catalog::BundledResources::SyncWorker, feature_category: :pipeline_composition do
  subject(:perform) { described_class.new.perform }

  it_behaves_like 'an idempotent worker'

  it 'runs the sync and logs its result' do
    expect_next_instance_of(Ci::Catalog::BundledResources::SyncService) do |service|
      expect(service).to receive(:execute).and_return(ServiceResponse.success(payload: { versions_synced: 2 }))
    end

    worker = described_class.new
    expect(worker).to receive(:log_hash_metadata_on_done).with(status: :success, reason: nil, versions_synced: 2)

    worker.perform
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(ci_catalog_bundled_components_sync: false)
    end

    it 'does not sync' do
      expect(Ci::Catalog::BundledResources::SyncService).not_to receive(:new)

      perform
    end
  end
end
