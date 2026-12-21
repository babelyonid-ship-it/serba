# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BulkImports::Export, feature_category: :importers do
  include ::EE::GeoHelpers

  describe '#remove_existing_upload!', feature_category: :geo_replication do
    let_it_be(:primary) { create(:geo_node, :primary) }
    let_it_be(:secondary) { create(:geo_node) }

    let(:export) { create(:bulk_import_export) }
    let!(:export_upload) { create(:bulk_import_export_upload, :with_export_file, export: export) }
    let!(:upload) { export_upload.uploads.first }
    let!(:blob_path) { export_upload.export_file.relative_path.to_s }

    before do
      stub_current_geo_node(primary)
    end

    shared_examples 'publishing a Geo delete event' do |replicable_name|
      it 'publishes a Geo delete event with the location of the removed file', :aggregate_failures do
        delete_events = Geo::Event.where(replicable_name: replicable_name, event_name: :deleted)

        expect { export.remove_existing_upload! }.to change { delete_events.count }.by(1)

        expect(delete_events.last.payload).to include(
          'model_record_id' => upload.id,
          'blob_path' => blob_path,
          'uploader_class' => 'BulkImports::ExportUploader'
        )
      end
    end

    context 'when the upload partition is replicated' do
      before do
        stub_feature_flags(geo_upload_replication: false)
      end

      it_behaves_like 'publishing a Geo delete event', :bulk_import_export_upload_upload
    end

    context 'when all uploads are replicated together' do
      it_behaves_like 'publishing a Geo delete event', :upload
    end
  end
end
