# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundMigration::BackfillOauthOpenidRequestsResourceOwnerId,
  feature_category: :system_access do
  include_examples 'desired sharding key backfill job' do
    let(:batch_table) { :oauth_openid_requests }
    let(:backfill_column) { :resource_owner_id }
    let(:batch_column) { :id }
    let(:backfill_via_table) { :oauth_access_grants }
    let(:backfill_via_column) { :resource_owner_id }
    let(:backfill_via_foreign_key) { :access_grant_id }
  end

  describe '#perform' do
    let(:organization) { table(:organizations).create!(name: 'org', path: 'org') }
    let(:grant) do
      table(:oauth_access_grants).create!(
        resource_owner_id: 101, application_id: 1, token: 'token', expires_in: 600,
        redirect_uri: 'https://example.com', created_at: Time.current, organization_id: organization.id
      )
    end

    let!(:request_to_fill) { create_request(resource_owner_id: nil) }
    let!(:request_already_set) { create_request(resource_owner_id: 202) }

    subject(:backfill_job) do
      described_class.new(
        start_id: request_to_fill.id,
        end_id: request_already_set.id,
        batch_table: :oauth_openid_requests,
        batch_column: :id,
        sub_batch_size: 10,
        pause_ms: 0,
        connection: ApplicationRecord.connection,
        job_arguments: [:resource_owner_id, :oauth_access_grants, :resource_owner_id, :access_grant_id]
      )
    end

    it 'copies resource_owner_id from the grant to requests where it is NULL', :aggregate_failures do
      backfill_job.perform

      expect(request_to_fill.reload.resource_owner_id).to eq(101)
      expect(request_already_set.reload.resource_owner_id).to eq(202)
    end

    def create_request(resource_owner_id:)
      table(:oauth_openid_requests).create!(
        access_grant_id: grant.id, nonce: 'nonce', organization_id: organization.id,
        resource_owner_id: resource_owner_id
      )
    end
  end
end
