# frozen_string_literal: true

require 'spec_helper'

RSpec.describe JiraConnect::ApplicationController, feature_category: :integrations do
  controller(described_class) do
    skip_before_action :verify_atlassian_jwt!

    def index
      head(forge_invocation_token ? :ok : :forbidden)
    end
  end

  it 'ignores a Forge Invocation Token on an action that does not accept one', :aggregate_failures do
    expect(Atlassian::Forge::InvocationToken).not_to receive(:verified)

    request.headers['Authorization'] = 'Bearer token'
    get :index

    expect(response).to have_gitlab_http_status(:forbidden)
  end

  context 'on an action that accepts a Forge Invocation Token' do
    controller(described_class) do
      skip_before_action :verify_atlassian_jwt!
      accept_forge_invocation_token :index

      def index
        head(forge_invocation_token ? :ok : :forbidden)
      end
    end

    before do
      request.headers['Authorization'] = 'Bearer token'
    end

    it 'verifies the token with the expiry leeway' do
      expect(Atlassian::Forge::InvocationToken).to receive(:verified)
        .with('token', require_audience: true, exp_leeway: Atlassian::Forge::InvocationToken::EXP_LEEWAY_SECONDS)
        .and_return(nil)

      get :index
    end

    context 'when jira_connect_forge_fit_exp_leeway is disabled' do
      before do
        stub_feature_flags(jira_connect_forge_fit_exp_leeway: false)
      end

      it 'verifies the token without a leeway' do
        expect(Atlassian::Forge::InvocationToken).to receive(:verified)
          .with('token', require_audience: true, exp_leeway: 0)
          .and_return(nil)

        get :index
      end
    end
  end
end
