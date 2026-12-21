# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ClickHouse::MigrationSupport::API::Migrations, :api, :clean_gitlab_redis_shared_state,
  click_house: :without_migrations, feature_category: :database do
  using RSpec::Parameterized::TableSyntax

  include ClickHouseSchemaHelpers

  let_it_be(:admin) { create(:admin) }
  let(:params) { {} }
  let(:migrations_dir) { expand_fixture_path('click_house/migrations/table_creation_with_down_method') }

  before do
    allow(ClickHouse::MigrationSupport::Migrator).to receive(:migrations_paths)
      .with(:main, include_post_deployment: true)
      .and_return(migrations_dir)
  end

  shared_examples 'a request for a ClickHouse database' do
    context 'when the database is not configured' do
      before do
        allow(ClickHouse::Client).to receive(:database_configured?).with(:main).and_return(false)
      end

      it 'returns 404', :aggregate_failures do
        perform_request

        expect(response).to have_gitlab_http_status(:not_found)
        expect(json_response['message']).to eq("ClickHouse database 'main' is not configured")
      end
    end

    context 'when the database is not a ClickHouse database' do
      let(:params) { { database: 'ci' } }

      it 'returns 400', :aggregate_failures do
        perform_request

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['error']).to eq('database does not have a valid value')
      end
    end
  end

  describe 'GET /admin/clickhouse/migrations/pending' do
    let(:path) { '/admin/clickhouse/migrations/pending' }

    subject(:perform_request) { get api(path, admin, admin_mode: true), params: params }

    before do
      ClickHouse::MigrationSupport::SchemaMigration.new(ClickHouse::Connection.new(:main)).create!(version: '1')
    end

    it_behaves_like 'GET request permissions for admin mode'

    it_behaves_like 'authorizing granular token permissions', :read_database_migration do
      let(:boundary_object) { :instance }
      let(:user) { admin }
      let(:request) { get api(path, personal_access_token: pat), params: params }
    end

    it_behaves_like 'a request for a ClickHouse database'

    it 'lists the pending migrations', :aggregate_failures do
      perform_request

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to eq(
        'pending_migrations' => [
          { 'version' => 2, 'name' => 'CreateAnotherTable', 'filename' => '2_create_another_table.rb' }
        ],
        'database' => 'main',
        'total_pending' => 1
      )
    end
  end

  describe 'POST /admin/clickhouse/migrations/:timestamp/mark' do
    let(:version) { 2 }
    let(:path) { "/admin/clickhouse/migrations/#{version}/mark" }

    subject(:perform_request) { post api(path, admin, admin_mode: true), params: params }

    it_behaves_like 'POST request permissions for admin mode'

    it_behaves_like 'authorizing granular token permissions', :mark_database_migration,
      expected_success_status: :created do
      let(:boundary_object) { :instance }
      let(:user) { admin }
      let(:request) { post api(path, personal_access_token: pat), params: params }
    end

    it_behaves_like 'a request for a ClickHouse database'

    it 'marks the migration as executed', :aggregate_failures do
      expect { perform_request }.to change { active_schema_migrations_count }.from(0).to(1)

      expect(response).to have_gitlab_http_status(:created)
    end

    context 'when the version is not a positive integer' do
      where(:version) { ['abc', 0, -1] }

      with_them do
        it 'returns 400 without recording anything', :aggregate_failures do
          expect { perform_request }.not_to change { active_schema_migrations_count }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['error']).to start_with('timestamp')
        end
      end
    end

    where(:reason, :status) do
      :invalid_version   | :bad_request
      :not_found         | :not_found
      :migration_running | :conflict
      :already_marked    | :unprocessable_entity
    end

    with_them do
      before do
        allow_next_instance_of(ClickHouse::MigrationSupport::MarkMigrationService) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Reason', reason: reason))
        end
      end

      it 'returns the status and the message of the error', :aggregate_failures do
        perform_request

        expect(response).to have_gitlab_http_status(status)
        expect(json_response['message']).to eq('Reason')
      end
    end

    context 'when the migration is already marked complete' do
      before do
        post api(path, admin, admin_mode: true)
      end

      it 'returns 422', :aggregate_failures do
        perform_request

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
        expect(json_response['message'])
          .to eq("Migration version '2' is already marked complete on ClickHouse database main")
      end
    end
  end
end
