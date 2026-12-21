# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::LazyMount, :aggregate_failures, type: :request, feature_category: :api do
  let(:mounted_app) { Rails.application.routes.routes.find { |route| route.name == 'api_api' }.app.app }

  describe '.target' do
    context 'when not in development' do
      it 'is API::API, which the routes mount' do
        expect(described_class.target).to eq(::API::API)
        expect(mounted_app).to eq(::API::API)
      end

      it 'is API::API even when GITLAB_LAZY_API_MOUNT is true' do
        stub_env('GITLAB_LAZY_API_MOUNT', 'true')

        expect(described_class.target).to eq(::API::API)
      end
    end

    context 'when in development' do
      before do
        stub_rails_env('development')
      end

      it 'is the lazy mount by default' do
        stub_env('GITLAB_LAZY_API_MOUNT', nil)

        expect(described_class.target).to eq(described_class)
      end

      it 'is API::API when GITLAB_LAZY_API_MOUNT is false' do
        stub_env('GITLAB_LAZY_API_MOUNT', 'false')

        expect(described_class.target).to eq(::API::API)
      end
    end
  end

  describe '.app' do
    it 'is API::API, with the Rails logger as the Grape logger' do
      original_logger = ::API::API.logger
      ::API::API.logger(Logger.new(File::NULL))

      expect(described_class.app).to eq(::API::API)
      expect(::API::API.logger).to equal(Rails.logger)
    ensure
      ::API::API.logger(original_logger)
    end
  end

  context 'when the routes mount the lazy app' do
    before do
      allow(described_class).to receive(:target).and_return(described_class)
      Rails.application.reload_routes!
    end

    after(:all) do
      Rails.application.reload_routes!
    end

    it 'serves API requests and keeps web routes' do
      expect(mounted_app).to eq(described_class)

      get '/api/v4/projects'
      expect(response).to have_gitlab_http_status(:ok)

      get '/users/sign_in'
      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'still resolves endpoints for the rate limiter' do
      resolver = Gitlab::RackAttack::LabkitRateLimit::EndpointResolver.instance

      expect(resolver.resolve(Rack::MockRequest.env_for('/api/v4/projects')).first).to eq('GET /api/:version/projects')
      expect(resolver.resolve(Rack::MockRequest.env_for('/users/sign_in')).first).to eq('SessionsController#new')
    end
  end
end
