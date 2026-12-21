# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthApplications::CreateFromClientMetadataDocumentService, feature_category: :system_access do
  include StubRequests

  let_it_be(:organization) { create(:organization) }
  let_it_be(:user) { create(:user) }

  let(:url) { 'https://client.example.com/oauth/client.json' }
  let(:client_name) { 'Example MCP client' }
  let(:document) do
    {
      client_id: url,
      client_name: client_name,
      redirect_uris: ['http://127.0.0.1:33418/callback', 'cursor://anysphere.cursor-mcp/oauth/callback'],
      token_endpoint_auth_method: 'none'
    }
  end

  let!(:document_request) do
    stub_full_request(url, port: 443).to_return(status: 200, body: document.to_json,
      headers: { 'Content-Type' => 'application/json' })
  end

  let(:ip_address) { '198.51.100.1' }
  let(:request) { request_from(ip_address) }

  subject(:result) do
    described_class.new(url: url, organization: organization, user: user, request: request).execute
  end

  def request_from(ip)
    ActionDispatch::TestRequest.create('REMOTE_ADDR' => ip, 'PATH_INFO' => '/oauth/authorize')
  end

  shared_examples 'logs the failure' do |reason|
    it 'logs why the client could not connect' do
      allow(Gitlab::AppLogger).to receive(:warn).and_call_original

      result

      expect(Gitlab::AppLogger).to have_received(:warn).with(hash_including(
        'message' => 'Could not create OAuth application from Client ID Metadata Document', 'cimd_url' => url,
        'error_type' => reason, 'error_message' => result.message,
        'gl_organization_id' => organization.id, 'gl_user_id' => user.id
      ))
    end
  end

  it 'creates a public, ownerless application from the document', :aggregate_failures do
    expect { result }.to change { Authn::OauthApplication.count }.by(1)

    application = result.payload[:application]
    expect(result).to be_success
    expect(application).to have_attributes(
      name: 'Example MCP client (client.example.com)',
      redirect_uri: "http://127.0.0.1:33418/callback\ncursor://anysphere.cursor-mcp/oauth/callback",
      cimd_url: url,
      organization: organization,
      owner: nil,
      confidential: false,
      dynamic: false
    )
    expect(application.scopes.to_a).to eq(['mcp'])
  end

  it 'logs who caused the application to be created' do
    allow(Gitlab::AppLogger).to receive(:info).and_call_original

    application = result.payload[:application]

    expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
      'message' => 'Created OAuth application from Client ID Metadata Document', 'cimd_url' => url,
      'application_id' => application.id, 'gl_organization_id' => organization.id, 'gl_user_id' => user.id
    ))
  end

  context 'when the organization already has an application for the URL' do
    let_it_be(:existing) do
      create(:oauth_application, organization: organization, cimd_url: 'https://client.example.com/oauth/client.json',
        confidential: false)
    end

    it 'returns it without fetching the document or logging a creation', :aggregate_failures do
      allow(Gitlab::AppLogger).to receive(:info).and_call_original

      expect(result.payload[:application]).to eq(existing)
      expect(document_request).not_to have_been_requested
      expect(Gitlab::AppLogger).not_to have_received(:info)
        .with(hash_including('message' => 'Created OAuth application from Client ID Metadata Document'))
    end
  end

  context 'when another organization has an application for the URL' do
    before do
      create(:oauth_application, cimd_url: url, confidential: false)
    end

    it 'creates one for this organization' do
      expect(result.payload[:application].organization).to eq(organization)
    end
  end

  context 'when a concurrent request creates the application first' do
    it 'returns that application' do
      concurrent = nil
      allow(Authn::OauthApplication).to receive(:create).and_wrap_original do |original, *args, **kwargs|
        concurrent = create(:oauth_application, organization: organization, cimd_url: url, confidential: false)
        original.call(*args, **kwargs)
      end

      expect(result.payload[:application]).to eq(concurrent)
    end
  end

  context 'when the document cannot be used' do
    let(:document) { super().merge(client_id: 'https://other.example.com/client.json') }

    it 'returns the fetch error without creating an application', :aggregate_failures do
      expect { result }.not_to change { Authn::OauthApplication.count }

      expect(result).to be_error
      expect(result.reason).to eq(:invalid_document)
      expect(result.message).to eq('Client ID Metadata Document client_id does not match the document URL')
    end

    it_behaves_like 'logs the failure', :invalid_document
  end

  context 'when the application fails validation' do
    before do
      allow_next_instance_of(Authn::OauthApplications::FetchClientMetadataDocumentService) do |service|
        allow(service).to receive(:execute)
          .and_return(ServiceResponse.success(payload: { client_name: client_name, redirect_uris: ['callback'] }))
      end
    end

    it 'returns the validation errors', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:invalid_document)
      expect(result.message).to start_with('Client ID Metadata Document is not valid: ')
    end

    it_behaves_like 'logs the failure', :invalid_document
  end

  context 'when the user has created too many applications', :clean_gitlab_redis_rate_limiting do
    let_it_be(:other_user) { create(:user) }

    def register(index, as: user, from: ip_address)
      client_url = "https://client.example.com/oauth/client-#{index}.json"
      stub_full_request(client_url, port: 443).to_return(status: 200,
        body: document.merge(client_id: client_url).to_json, headers: { 'Content-Type' => 'application/json' })

      described_class.new(url: client_url, organization: organization, user: as, request: request_from(from)).execute
    end

    before do
      10.times { |i| register(i) }
    end

    it 'rejects the 11th new client without fetching the document', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:rate_limited)
      expect(result.payload[:retry_after]).to eq(1.hour.to_i)
      expect(document_request).not_to have_been_requested
    end

    it 'does not count a throttled user against the IP limit' do
      10.times { |i| register(20 + i, from: '198.51.100.3') }

      expect(register(30, as: other_user, from: '198.51.100.3')).to be_success
    end

    it 'logs the throttled request to auth.log' do
      allow(Gitlab::AuthLogger).to receive(:error).and_call_original

      result

      expect(Gitlab::AuthLogger).to have_received(:error).with(hash_including(
        message: 'Application_Rate_Limiter_Request',
        env: :oauth_client_id_metadata_document_registration_request_limit,
        remote_ip: ip_address, user_id: user.id
      ))
    end

    it_behaves_like 'logs the failure', :rate_limited

    it 'still lets other users on other IP addresses register a client' do
      expect(register(10, as: other_user, from: '198.51.100.2')).to be_success
    end

    it 'rejects other users on the same IP address' do
      expect(register(10, as: other_user).reason).to eq(:rate_limited)
    end

    it 'rejects the same user on another IP address' do
      expect(register(10, from: '198.51.100.2').reason).to eq(:rate_limited)
    end
  end
end
