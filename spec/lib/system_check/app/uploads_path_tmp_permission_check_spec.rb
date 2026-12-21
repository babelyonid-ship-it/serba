# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemCheck::App::UploadsPathTmpPermissionCheck, feature_category: :geo_replication do
  subject(:system_check) { described_class.new }

  describe '#check?' do
    let(:uploads_path) { Dir.mktmpdir }
    let(:tmp_path) { File.join(uploads_path, 'tmp') }

    before do
      Dir.mkdir(tmp_path)
      allow(system_check).to receive(:uploads_fullpath).and_return(uploads_path)
    end

    after do
      FileUtils.rm_rf(uploads_path)
    end

    it 'is true for an owned tmp directory with mode 0700' do
      File.chmod(0o700, tmp_path)

      expect(system_check.check?).to be(true)
    end

    it 'is false for a tmp directory with another mode' do
      File.chmod(0o755, tmp_path)

      expect(system_check.check?).to be(false)
    end

    it 'is false for a tmp directory owned by another user' do
      File.chmod(0o700, tmp_path)
      allow(File).to receive(:owned?).with(tmp_path).and_return(false)

      expect(system_check.check?).to be(false)
    end
  end
end
