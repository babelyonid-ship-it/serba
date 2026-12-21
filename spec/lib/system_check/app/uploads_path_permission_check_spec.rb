# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemCheck::App::UploadsPathPermissionCheck, feature_category: :geo_replication do
  subject(:system_check) { described_class.new }

  describe '#check?' do
    let(:uploads_path) { Dir.mktmpdir }

    before do
      allow(system_check).to receive(:uploads_fullpath).and_return(uploads_path)
    end

    after do
      FileUtils.rm_rf(uploads_path)
    end

    it 'is true for a directory with mode 0700' do
      File.chmod(0o700, uploads_path)

      expect(system_check.check?).to be(true)
    end

    it 'is false for a directory with another mode' do
      File.chmod(0o755, uploads_path)

      expect(system_check.check?).to be(false)
    end
  end
end
