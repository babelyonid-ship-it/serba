# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BulkImports::FileTransfer::GroupConfig, feature_category: :importers do
  let_it_be(:exportable) { create(:group) }

  let(:offline) { false }

  subject(:config) { described_class.new(exportable, offline: offline) }

  describe '#portable_relations' do
    context 'when group wikis are licensed' do
      before do
        stub_licensed_features(group_wikis: true)
      end

      it 'excludes wiki for direct transfer' do
        expect(config.portable_relations).not_to include('wiki')
      end

      context 'when exporting for offline transfer' do
        let(:offline) { true }

        it 'includes wiki' do
          expect(config.portable_relations).to include('wiki')
        end
      end
    end

    context 'when group wikis are not licensed' do
      before do
        stub_licensed_features(group_wikis: false)
      end

      context 'when exporting for offline transfer' do
        let(:offline) { true }

        it 'excludes wiki' do
          expect(config.portable_relations).not_to include('wiki')
        end
      end
    end
  end

  describe '#file_relation?' do
    before do
      stub_licensed_features(group_wikis: true)
    end

    it 'returns true for wiki even without the offline flag' do
      expect(config.file_relation?('wiki')).to be(true)
    end
  end

  describe '#export_service_for' do
    before do
      stub_licensed_features(group_wikis: true)
    end

    it 'returns FileExportService for wiki even without the offline flag' do
      expect(config.export_service_for('wiki')).to eq(BulkImports::FileExportService)
    end
  end
end
