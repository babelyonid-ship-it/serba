# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe PrepareAsyncIndexOnInstallablePackageFilesPackageIdFileNameId, feature_category: :package_registry do
  let(:async_indexes) { table(:postgres_async_indexes) }

  it 'prepares the partial index for async creation' do
    reversible_migration do |migration|
      migration.before -> {
        expect(async_indexes.where(name: described_class::INDEX_NAME)).to be_empty
      }

      migration.after -> {
        async_index = async_indexes.find_by(name: described_class::INDEX_NAME)

        expect(async_index.table_name).to eq('packages_package_files')
        expect(async_index.definition).to eq(
          'CREATE INDEX CONCURRENTLY "idx_pkgs_installable_package_files_on_package_id_file_name_id" ' \
            'ON "packages_package_files" ("package_id", "file_name", "id") WHERE status = 0'
        )
      }
    end
  end
end
