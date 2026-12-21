# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ClickHouse::MigrationSupport::ListPendingMigrationsService, click_house: :without_migrations,
  feature_category: :database do
  let(:connection) { ClickHouse::Connection.new(:main) }
  let(:schema_migration) { ClickHouse::MigrationSupport::SchemaMigration.new(connection) }

  subject(:pending_migrations) { described_class.new(database: :main).execute.payload[:migrations] }

  context 'with fixture migrations' do
    let(:migrations_dir) { expand_fixture_path('click_house/migrations/table_creation_with_down_method') }

    before do
      allow(ClickHouse::MigrationSupport::Migrator).to receive(:migrations_paths)
        .with(:main, include_post_deployment: true)
        .and_return(migrations_dir)
    end

    it 'lists the migrations that are not recorded as executed, sorted by version' do
      schema_migration.create!(version: '1')

      expect(pending_migrations).to eq([
        { version: 2, name: 'CreateAnotherTable', filename: '2_create_another_table.rb' }
      ])
    end

    it 'lists a migration that was rolled back' do
      schema_migration.create!(version: '1')
      schema_migration.create!(version: '2')
      schema_migration.create!(version: '2', active: 0)

      expect(pending_migrations.pluck(:version)).to eq([2])
    end

    context 'when the schema_migrations table does not exist' do
      before do
        ClickHouse::Client.execute('DROP TABLE schema_migrations', :main)
      end

      it 'lists every migration without creating the table', :aggregate_failures do
        expect(pending_migrations.pluck(:version)).to eq([1, 2])
        expect(schema_migration.table_exists?).to be(false)
      end
    end
  end

  context 'with the application migrations' do
    let(:post_deployment_versions) do
      Dir[Rails.root.join('db/click_house/post_migrate/main/*.rb')].map do |file|
        File.basename(file).split('_').first.to_i
      end
    end

    before do
      stub_env('SKIP_POST_DEPLOYMENT_MIGRATIONS', 'true')
    end

    it 'includes post-deployment migrations' do
      expect(pending_migrations.pluck(:version)).to include(*post_deployment_versions)
    end
  end
end
