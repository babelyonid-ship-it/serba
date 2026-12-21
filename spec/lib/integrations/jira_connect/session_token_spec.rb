# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Integrations::JiraConnect::SessionToken, feature_category: :integrations do
  let_it_be(:installation) { create(:jira_connect_installation) }

  let(:base_url) { 'https://gitlab.example.com/-/jira_connect' }
  let(:page_url) { "#{base_url}/subscriptions" }

  subject(:session_token) { described_class.new(installation, 'jira-account-1') }

  describe '#for_url' do
    it 'signs a minted token bound to the page URL', :aggregate_failures do
      token = Atlassian::JiraConnect::Jwt::Symmetric.new(session_token.for_url(page_url, base_url))

      expect(token.valid?(installation.shared_secret)).to be(true)
      expect(token.verify_qsh_claim("#{page_url}?jwt=x", 'GET', base_url)).to be(true)
      expect(token).to have_attributes(iss_claim: installation.client_key, sub_claim: 'jira-account-1')
      expect(token).to be_gitlab_minted
    end
  end

  describe '#for_context' do
    it 'signs a minted context token that expires in 15 minutes', :aggregate_failures, :freeze_time do
      token = session_token.for_context
      claims = Atlassian::Jwt.decode(token, installation.shared_secret).first

      expect(Atlassian::JiraConnect::Jwt::Symmetric.new(token)).to be_gitlab_minted
      expect(Atlassian::JiraConnect::Jwt::Symmetric.new(token).verify_context_qsh_claim).to be(true)
      expect(claims['exp']).to eq(15.minutes.from_now.to_i)
    end

    it 'uses the given expiry', :freeze_time do
      expires_at = 5.minutes.from_now.to_i
      token = session_token.for_context(expires_at: expires_at)

      expect(Atlassian::Jwt.decode(token, installation.shared_secret).first['exp']).to eq(expires_at)
    end

    it 'is refused after it expires' do
      token = session_token.for_context

      travel_to(16.minutes.from_now) do
        expect(Atlassian::JiraConnect::Jwt::Symmetric.new(token).valid?(installation.shared_secret)).to be(false)
      end
    end
  end
end
