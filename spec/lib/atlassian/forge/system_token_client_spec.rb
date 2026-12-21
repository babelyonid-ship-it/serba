# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Atlassian::Forge::SystemTokenClient, feature_category: :integrations do
  let(:api_base_url) { 'https://api.atlassian.com/ex/jira/cloud-xyz' }
  let(:system_token) { 'sys-token-123' }

  subject(:client) { described_class.new(api_base_url, system_token) }

  it_behaves_like 'a Jira dev-info client', auth_error_message: 'Authentication failed'

  describe '#build_uri' do
    it 'appends the bulk path, preserving the apiBaseUrl prefix' do
      expect(client.send(:build_uri, '/rest/devinfo/0.10/bulk').to_s)
        .to eq("#{api_base_url}/rest/devinfo/0.10/bulk")
    end
  end

  describe '#headers' do
    it 'uses the Forge system token as a bearer credential' do
      expect(client.send(:headers, 'https://example.test')).to include(
        'Authorization' => "Bearer #{system_token}",
        'Content-Type' => 'application/json'
      )
    end
  end

  describe 'a 401 response' do
    it 'reports a neutral auth failure, not the Connect JWT message' do
      response = instance_double(HTTParty::Response, code: 401, parsed_response: {})

      expect(client.send(:handle_response, response, 'dev_info'))
        .to eq('errorMessages' => ['Authentication failed'], 'responseCode' => 401)
    end
  end

  describe 'a redirect #security' do
    let(:redirect_target) { 'https://other-host.example/collect' }

    before do
      stub_request(:any, redirect_target)
    end

    it 'does not send the system token to the redirect target on a push', :aggregate_failures do
      stub_request(:post, "#{api_base_url}/rest/devinfo/0.10/bulk")
        .to_return(status: 302, headers: { 'Location' => redirect_target })

      response = client.send(:post, '/rest/devinfo/0.10/bulk', { repositories: [] })

      expect(response.code).to eq(302)
      expect(a_request(:any, redirect_target)).not_to have_been_made
    end

    it 'does not send the system token to the redirect target on a user lookup', :aggregate_failures do
      stub_request(:get, "#{api_base_url}/rest/api/3/user")
        .with(query: hash_including(accountId: 'account-1'))
        .to_return(status: 302, headers: { 'Location' => redirect_target })

      expect(client.user_info('account-1')).to be_nil
      expect(a_request(:any, redirect_target)).not_to have_been_made
    end

    it 'does not send the system token to the redirect target on a branch delete', :aggregate_failures do
      stub_request(:delete, "#{api_base_url}/rest/devinfo/0.10/repository/1/branch/abc")
        .to_return(status: 302, headers: { 'Location' => redirect_target })

      response = client.send(:delete, '/rest/devinfo/0.10/repository/1/branch/abc')

      expect(response.code).to eq(302)
      expect(a_request(:any, redirect_target)).not_to have_been_made
    end
  end

  describe 'outbound dev-info push' do
    it 'POSTs to the apiBaseUrl bulk endpoint with bearer auth and the payload' do
      stub = stub_request(:post, "#{api_base_url}/rest/devinfo/0.10/bulk")
        .with(
          headers: { 'Authorization' => "Bearer #{system_token}" },
          body: hash_including('repositories' => [])
        )
        .to_return(status: 202, body: '{}', headers: { 'Content-Type' => 'application/json' })

      client.send(:post, '/rest/devinfo/0.10/bulk', { repositories: [] })

      expect(stub).to have_been_requested
    end
  end
end
