# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Checks::LfsCheck, feature_category: :source_code_management do
  include_context 'changes access checks context'

  subject(:lfs_check) { described_class.new(changes_access) }

  let(:blob_object) { project.repository.blob_at_branch('lfs', 'files/lfs/lfs_object.iso') }

  before do
    allow_next_instance_of(Gitlab::Git::LfsChanges) do |instance|
      allow(instance).to receive(:new_pointers) { [blob_object] }
    end
  end

  describe '#validate!' do
    context 'with LFS not enabled' do
      before do
        allow(project).to receive(:lfs_enabled?).and_return(false)
      end

      it 'skips integrity check' do
        allow_next_instance_of(Gitlab::Git::LfsChanges) do |instance|
          expect(instance).not_to receive(:new_pointers)
        end

        lfs_check.validate!
      end
    end

    context 'with LFS enabled' do
      before do
        allow(project).to receive(:lfs_enabled?).and_return(true)
      end

      context 'with deletion' do
        shared_examples 'a skipped integrity check' do
          it 'skips integrity check' do
            expect(Gitlab::Metrics::Lfs).to receive_message_chain(:check_objects_error_rate, :increment).with(
              error: false, labels: {})

            expect(project.repository).not_to receive(:new_objects)
            allow_next_instance_of(Gitlab::Git::LfsChanges) do |instance|
              expect(instance).not_to receive(:new_pointers)
            end

            lfs_check.validate!
          end
        end

        context 'with missing newrev' do
          it_behaves_like 'a skipped integrity check' do
            let(:changes) { [{ oldrev: oldrev, ref: ref }] }
          end
        end

        context 'with blank newrev' do
          it_behaves_like 'a skipped integrity check' do
            let(:changes) { [{ oldrev: oldrev, newrev: Gitlab::Git::SHA1_BLANK_SHA, ref: ref }] }
          end
        end
      end

      it 'fails if any LFS blobs are missing' do
        expect(Gitlab::Metrics::Lfs).to receive_message_chain(:check_objects_error_rate, :increment).with(error: true,
          labels: {})

        expect { lfs_check.validate! }.to raise_error(Gitlab::GitAccess::ForbiddenError, /LFS objects are missing/)
      end

      it 'succeeds if LFS objects have already been uploaded' do
        lfs_object = create(:lfs_object, oid: blob_object.lfs_oid)
        create(:lfs_objects_project, project: project, lfs_object: lfs_object)

        expect(Gitlab::Metrics::Lfs).to receive_message_chain(:check_objects_error_rate, :increment).with(error: false,
          labels: {})

        expect { lfs_check.validate! }.not_to raise_error
      end
    end
  end
end
