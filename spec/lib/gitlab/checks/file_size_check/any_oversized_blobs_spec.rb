# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Checks::FileSizeCheck::AnyOversizedBlobs, feature_category: :source_code_management do
  let_it_be(:project) { create(:project, :public, :repository) }
  let(:any_blob) do
    described_class.new(
      project: project,
      changes: [{ newrev: 'bf12d2567099e26f59692896f73ac819bae45b00' }],
      file_size_limit_megabytes: 1)
  end

  describe '#find' do
    subject(:oversized_blobs) { any_blob.find }

    # SHA of the 2-mb-file branch
    let(:newrev) { 'bf12d2567099e26f59692896f73ac819bae45b00' }

    before do
      # Delete branch so Repository#new_blobs can return results
      project.repository.delete_branch('2-mb-file')
    end

    it 'returns the blob exceeding the file size limit' do
      expect(oversized_blobs).to contain_exactly(kind_of(Gitlab::Git::Blob))
      expect(oversized_blobs[0].path).to eq('file.bin')
    end
  end
end
