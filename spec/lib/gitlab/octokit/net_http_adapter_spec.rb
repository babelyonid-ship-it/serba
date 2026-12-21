# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Octokit::NetHttpAdapter, feature_category: :importers do
  using RSpec::Parameterized::TableSyntax

  let(:adapter) { described_class.new(->(env) { env }) }
  let(:request_options) { {} }
  let(:candidates) { nil }
  let(:url) { URI('https://github.example.com/api/v3') }
  let(:env) do
    Faraday::Env.from(
      method: :get,
      url: url,
      request: Faraday::RequestOptions.from(request_options),
      ssl: Faraday::SSLOptions.new,
      request_headers: {}
    ).tap { |env| env[:gitlab_candidate_addresses] = candidates }
  end

  describe '#build_connection' do
    subject(:connection) { adapter.build_connection(env) }

    it 'builds a Gitlab::HTTP_V2::NetHttpAdapter connection' do
      expect(connection).to be_a(Gitlab::HTTP_V2::NetHttpAdapter)
      expect(connection.address).to eq('github.example.com')
      expect(connection.port).to eq(443)
      expect(connection.proxy_address).to be_nil
    end

    context 'when the URL has no port' do
      where(:scheme, :expected_port) do
        'https' | 443
        'http'  | 80
      end

      with_them do
        let(:url) { URI("#{scheme}://github.example.com/api/v3").tap { |uri| uri.port = nil } }

        it 'uses the default port of the scheme' do
          expect(connection.port).to eq(expected_port)
        end
      end
    end

    context 'with a proxy' do
      let(:request_options) do
        { proxy: Faraday::ProxyOptions.from(uri: URI('http://proxy.example.com:3128'), user: 'user', password: 'pass') }
      end

      it 'keeps the proxy settings' do
        expect(connection).to be_a(Gitlab::HTTP_V2::NetHttpAdapter)
        expect(connection.proxy_address).to eq('proxy.example.com')
        expect(connection.proxy_port).to eq(3128)
        expect(connection.proxy_user).to eq('user')
        expect(connection.proxy_pass).to eq('pass')
      end
    end

    context 'with pinned IPs' do
      let(:candidates) { ['93.184.216.34'] }

      it 'copies them and keeps the hostname as address' do
        expect(connection.gitlab_candidate_addresses).to eq(['93.184.216.34'])
        expect(connection.address).to eq('github.example.com')
        expect(connection.hostname_override).to be_nil
      end

      where(:timeout_option, :expected_open_timeout) do
        nil           | 10
        :open_timeout | 30
        :timeout      | 30
      end

      with_them do
        let(:request_options) { timeout_option ? { timeout_option => 30 } : {} }

        it 'uses a 10s open timeout unless the request sets its own' do
          expect(connection.open_timeout).to eq(expected_open_timeout)
        end
      end
    end

    context 'without pinned IPs' do
      it 'leaves the candidates and the Net::HTTP default open timeout alone' do
        expect(connection.gitlab_candidate_addresses).to be_nil
        expect(connection.open_timeout).to eq(Net::HTTP.new('github.example.com').open_timeout)
      end
    end
  end
end
