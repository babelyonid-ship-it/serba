# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::PackageFile, feature_category: :package_registry do
  include ::EE::GeoHelpers

  describe '.search' do
    let_it_be_with_reload(:package_file1) { create(:package_file) }
    let_it_be(:package_file2) { create(:package_file) }

    context 'when search query is empty' do
      it 'returns all records' do
        result = described_class.search('')

        expect(result).to contain_exactly(package_file1, package_file2)
      end
    end

    context 'when search query is not empty' do
      context 'without matches' do
        it 'filters all package files' do
          result = described_class.search('something_that_does_not_exist')

          expect(result).to be_empty
        end
      end

      context 'with matches' do
        context 'with matches by attributes' do
          where(:searchable_attributes) { described_class::EE_SEARCHABLE_ATTRIBUTES }

          before do
            # Use update_column to bypass attribute validations like regex formatting, checksum, etc.
            package_file1.update_column(searchable_attributes, 'any_keyword')
          end

          with_them do
            it 'returns filtered package_files limited to 500 records' do
              expect_any_instance_of(described_class) do |instance|
                expect(instance).to receive(:limit).and_return(500)
              end

              result = described_class.search('any_keyword')

              expect(result).to contain_exactly(package_file1)
            end
          end
        end
      end
    end
  end

  describe 'Geo replication', feature_category: :geo_replication do
    describe 'associations' do
      it 'has one verification state table class' do
        is_expected
          .to have_one(:package_file_state)
          .class_name('Geo::PackageFileState')
          .inverse_of(:package_file)
          .autosave(false)
      end
    end

    include_examples 'a verifiable model for verification state' do
      before do
        stub_package_file_object_storage
      end

      let(:verifiable_model_record) do
        build(:package_file)
      end

      let(:unverifiable_model_record) do
        build(:package_file,
          file_store: ObjectStorage::Store::REMOTE,
          package: create(:maven_package)
        )
      end
    end

    describe 'replacing the file' do
      let_it_be(:primary) { create(:geo_node, :primary) }
      let_it_be(:secondary) { create(:geo_node) }

      let(:package_file) { create(:package_file, :npm, :verification_succeeded) }
      let(:new_file) { fixture_file_upload('spec/fixtures/packages/npm/foo-1.0.1.tgz') }

      subject(:replace_file) { package_file.update!(file: new_file, file_name: 'replaced-1.0.1.tgz') }

      context 'on a primary site' do
        before do
          stub_current_geo_node(primary)
        end

        it 'marks the file for verification' do
          expect { replace_file }
            .to change { package_file.reload.verification_state }
            .from(described_class.verification_state_value(:verification_succeeded))
            .to(described_class.verification_state_value(:verification_pending))
        end

        it 'sends a checksum that is already running back to pending' do
          package_file.verification_started!
          running_verification = described_class.includes(:package_file_state).find(package_file.id)
          calculation_started_at = Time.current

          replace_file
          running_verification.verification_succeeded_with_checksum!('stale', calculation_started_at)

          expect(package_file.reload.verification_state)
            .to eq(described_class.verification_state_value(:verification_pending))
        end

        it 'sends back to pending a checksum that ran during the replace' do
          package_file = create(:package_file, :npm)
          allow(package_file).to receive(:save_verification_details).and_wrap_original do |original|
            original.call
            other_worker = described_class.find(package_file.id)
            other_worker.verification_started!
            other_worker.verification_succeeded_with_checksum!('stale', Time.current)
          end

          package_file.update!(file: new_file, file_name: 'replaced-1.0.1.tgz')

          expect(package_file.reload.verification_state)
            .to eq(described_class.verification_state_value(:verification_pending))
        end

        it 'marks the file for verification after the transaction commits' do
          described_class.transaction do
            replace_file

            other_worker = described_class.find(package_file.id)
            other_worker.verification_started!
            other_worker.verification_succeeded_with_checksum!('stale', Time.current)
          end

          expect(package_file.reload.verification_state)
            .to eq(described_class.verification_state_value(:verification_pending))
        end

        it 'logs the error and does not fail the update when the state cannot be saved' do
          allow(package_file.replicator).to receive(:verify_async).and_raise(StandardError, 'state error')

          expect(package_file).to receive(:log_error)
            .with('Geo could not mark the replaced package file for verification', anything)
          expect { replace_file }.not_to raise_error
        end

        it 'keeps the verification state when the file is not replaced' do
          expect { package_file.update!(size: 1) }.not_to change { package_file.reload.verification_state }
        end

        context 'when verification is disabled' do
          before do
            package_file
            stub_feature_flags(geo_package_file_replication: false, geo_package_file_force_primary_checksumming: false)
          end

          it 'keeps the verification state' do
            expect { replace_file }.not_to change { package_file.reload.verification_state }
          end
        end

        context 'when the file is not verifiable' do
          before do
            allow(package_file).to receive(:in_verifiables?).and_return(false)
          end

          it 'keeps the verification state' do
            expect { replace_file }.not_to change { package_file.reload.verification_state }
          end
        end
      end

      context 'on a secondary site' do
        let(:registry) { create(:geo_package_file_registry, :verification_succeeded, package_file: package_file) }

        before do
          stub_current_geo_node(primary)
          registry
          stub_current_geo_node(secondary)
        end

        it 'keeps the verification state of the registry' do
          expect { replace_file }.not_to change { registry.reload.verification_state }
        end
      end
    end

    describe 'replication/verification' do
      let_it_be(:group_1) { create(:group, organization: create(:organization)) }
      let_it_be(:group_2) { create(:group, organization: create(:organization)) }
      let_it_be(:nested_group_1) { create(:group, parent: group_1) }
      let_it_be(:project_1) { create(:project, group: group_1) }
      let_it_be(:project_2) { create(:project, group: nested_group_1) }
      let_it_be(:project_3) { create(:project, group: group_2) }

      let_it_be(:package_1) { create(:conan_package, without_package_files: true, project: project_1) }
      let_it_be(:package_2) { create(:conan_package, without_package_files: true, project: project_2) }
      let_it_be(:package_3) { create(:conan_package, without_package_files: true, project: project_1) }
      let_it_be(:package_4) { create(:conan_package, without_package_files: true, project: project_3) }

      # Package file for the root group
      let_it_be(:first_replicable_and_in_selective_sync) do
        create(:conan_package_file, package: package_1)
      end

      # Package file for a subgroup
      let_it_be(:second_replicable_and_in_selective_sync) do
        create(:conan_package_file, package: package_2)
      end

      # Package file for a subgroup and on object storage
      let_it_be(:third_replicable_on_object_storage_and_in_selective_sync) do
        RSpec::Mocks.with_temporary_scope do
          stub_package_file_object_storage(enabled: true)
          create(:conan_package_file, :object_storage, package: package_3)
        end
      end

      # Package file for a group not in selective sync
      let_it_be(:last_replicable_and_not_in_selective_sync) do
        create(:conan_package_file, package: package_4)
      end

      include_examples 'Geo Framework selective sync behavior'
    end
  end
end
