# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Rspack::DevServerMiddleware, feature_category: :tooling do
  let(:app) { ->(_env) { [200, {}, ['from app']] } }
  # WebMock can't intercept Rack::Proxy's streaming responses
  let(:options) { { proxy_path: 'assets/webpack', proxy_host: 'rspack.test', proxy_port: 3999, streaming: false } }
  let(:path) { '/assets/webpack/main.js' }
  let(:env) { Rack::MockRequest.env_for(path).merge('REQUEST_PATH' => +path) }

  subject(:middleware) { described_class.new(app, options) }

  before do
    stub_request(:get, %r{\Ahttps?://(rspack\.test:3999|localhost:3808)/}).to_return(status: 200, body: 'from rspack')
  end

  it 'proxies requests under the proxy path to the dev server' do
    middleware.call(env)

    expect(WebMock).to have_requested(:get, 'http://rspack.test:3999/assets/webpack/main.js')
      .with(headers: { 'Host' => 'rspack.test:3999' })
  end

  it 'passes other requests to the app', :aggregate_failures do
    env['PATH_INFO'] = '/dashboard'

    expect(middleware.call(env)).to eq([200, {}, ['from app']])
    expect(WebMock).not_to have_requested(:any, /rspack/)
  end

  context 'without a proxy path' do
    let(:options) { {} }

    it 'passes every request to the app' do
      expect(middleware.call(env)).to eq([200, {}, ['from app']])
    end
  end

  context 'without a host and port' do
    let(:options) { { proxy_path: 'assets/webpack', streaming: false } }

    it 'proxies to localhost:3808' do
      middleware.call(env)

      expect(WebMock).to have_requested(:get, 'http://localhost:3808/assets/webpack/main.js')
    end
  end

  context 'when the dev server uses HTTPS' do
    let(:options) { super().merge(proxy_https: true) }

    it 'proxies over HTTPS' do
      middleware.call(env)

      expect(WebMock).to have_requested(:get, 'https://rspack.test:3999/assets/webpack/main.js')
    end
  end

  context 'with a relative URL root' do
    let(:env) do
      Rack::MockRequest.env_for(path, 'SCRIPT_NAME' => '/gitlab')
        .merge('REQUEST_PATH' => "/gitlab#{path}")
    end

    before do
      allow(Rails.application.config).to receive(:relative_url_root).and_return('/gitlab')
    end

    it 'strips the relative URL root before proxying', :aggregate_failures do
      middleware.call(env)

      expect(env['REQUEST_PATH']).to eq(path)
      expect(WebMock).to have_requested(:get, 'http://rspack.test:3999/assets/webpack/main.js')
    end
  end
end
