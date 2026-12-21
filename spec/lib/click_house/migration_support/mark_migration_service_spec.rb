# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ClickHouse::MigrationSupport::MarkMigrationService, :clean_gitlab_redis_shared_state,
  click_house: :without_migrations, feature_category: :database do
  include ClickHouseSchemaHelpers

  let(:lease_key) { ClickHouse::MigrationSupport::ExclusiveLock::MIGRATION_LEASE_KEY }
  let(:version) { '1' }

  subject(:execute) { described_class.new(database: :main, version: version).execute }

  # @note Counts without FINAL, because ReplacingMergeTree would collapse a duplicate row and hide it.
  def schema_migration_rows
    ClickHouse::Client.select('SELECT COUNT(*) AS count FROM schema_migrations', :main).first['count']
  end

  context 'with fixture migrations' do
    let(:migrations_dir) { expand_fixture_path('click_house/migrations/migration_with_error') }
    let(:post_deployment_migrations_dir) { expand_fixture_path('click_house/migrations/drop_table') }

    before do
      allow(ClickHouse::MigrationSupport::Migrator).to receive(:migrations_paths)
        .with(:main, include_post_deployment: true)
        .and_return([migrations_dir, post_deployment_migrations_dir])
    end

    it 'records the version without running the migration', :aggregate_failures do
      expect { execute }.to change { active_schema_migrations_count }.from(0).to(1)

      expect(execute).to be_success
      expect(schema_migrations).to contain_exactly(a_hash_including(version: '1', active: 1))
    end

    it 'returns a success message' do
      expect(execute.message).to eq("Successfully marked '1' as complete on ClickHouse database main")
    end

    it 'releases the migration lease' do
      execute

      expect(Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute).exists?).to be(false)
    end

    context 'when the version is only in the post-deployment migrations path' do
      let(:version) { '2' }

      it 'records the version' do
        expect { execute }.to change { active_schema_migrations_count }.from(0).to(1)
      end
    end

    context 'when the version is already marked complete' do
      before do
        described_class.new(database: :main, version: version).execute
      end

      it 'does not record it again', :aggregate_failures do
        expect { execute }.not_to change { schema_migration_rows }.from(1)

        expect(execute).to be_error
        expect(execute.reason).to eq(:already_marked)
        expect(execute.message).to eq("Migration version '1' is already marked complete on ClickHouse database main")
      end
    end

    context 'when no migration has the version' do
      let(:version) { '3' }

      it 'returns an error without recording anything', :aggregate_failures do
        expect { execute }.not_to change { active_schema_migrations_count }

        expect(execute.reason).to eq(:not_found)
        expect(execute.message).to eq("No ClickHouse migration with version '3' exists for the main database")
      end
    end

    context 'when a ClickHouse migration is running' do
      let!(:lease_uuid) { Gitlab::ExclusiveLease.new(lease_key, timeout: 1.minute).try_obtain }

      after do
        Gitlab::ExclusiveLease.cancel(lease_key, lease_uuid)
      end

      it 'returns an error without recording anything', :aggregate_failures do
        expect { execute }.not_to change { active_schema_migrations_count }

        expect(execute.reason).to eq(:migration_running)
        expect(execute.message).to start_with('A ClickHouse migration is running on database main')
        expect(Gitlab::ExclusiveLease.get_uuid(lease_key)).to eq(lease_uuid)
      end
    end

    where(:version) { [nil, '', '0', '01', '-1', 'abc', '1; DROP TABLE schema_migrations'] }

    with_them do
      it 'returns an error without recording anything', :aggregate_failures do
        expect { execute }.not_to change { active_schema_migrations_count }

        expect(execute.reason).to eq(:invalid_version)
        expect(execute.message).to eq('Must give a version argument that is a non-zero integer')
      end
    end
  end

  context 'with the application migrations' do
    let(:version) do
      File.basename(Dir[Rails.root.join('db/click_house/post_migrate/main/*.rb')].min).split('_').first
    end

    before do
      stub_env('SKIP_POST_DEPLOYMENT_MIGRATIONS', 'true')
    end

    it 'finds a post-deployment migration outside the Rails root directory' do
      Dir.chdir(Dir.tmpdir) do
        expect { execute }.to change { active_schema_migrations_count }.from(0).to(1)
      end
    end
  end
end
