# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Observability::O11yInstanceClient, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let(:user) { build_stubbed(:user) }
  let(:group) { build_stubbed(:group) }
  let(:service_url) { 'https://tenant.gitlab-o11y.com' }
  let(:o11y_settings) do
    instance_double(Observability::GroupO11ySetting, o11y_service_url: service_url, group: group)
  end

  let(:token) { 'signed.jwt.token' }
  let(:allowed) { true }
  let(:path) { '/api/v1/fields/keys' }
  let(:url) { "#{service_url}#{path}" }

  subject(:client) { described_class.new(o11y_settings: o11y_settings, user: user, source_type: 'mcp') }

  before do
    stub_ability(user, group, read_observability_portal: allowed)
    allow(Observability::O11yDelegatedToken).to receive(:encode)
      .with(user: user, o11y_settings: o11y_settings).and_return(token)
  end

  def json_response(data)
    { status: 200, body: Gitlab::Json.dump(data), headers: { 'Content-Type' => 'application/json' } }
  end

  describe '#get' do
    subject(:get_path) { client.get(path) }

    it 'sends a fresh delegated token and the source type, and returns the data envelope' do
      stub_request(:get, url)
        .with(
          query: { signal: 'logs', limit: '10' },
          headers: { 'Authorization' => "Bearer #{token}", 'X-Gitlab-Source-Type' => 'mcp' }
        )
        .to_return(json_response({ status: 'success', data: { 'keys' => {} } }))

      expect(client.get(path, query: { signal: 'logs', limit: 10, searchText: nil })).to eq('keys' => {})
    end

    it 'does not follow redirects', :aggregate_failures do
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => 'http://169.254.169.254/' })

      expect { get_path }.to raise_error(described_class::ResponseError, /HTTP 302/)
      expect(a_request(:get, 'http://169.254.169.254/')).not_to have_been_made
    end

    context 'when the instance returns an error' do
      where(:status, :body, :message) do
        400 | '{"error":{"message":"bad signal"}}' | 'bad signal'
        401 | '{"error":"unauthorized"}'           | 'Observability request failed (HTTP 401)'
        500 | '["internal error"]'                 | 'Observability request failed (HTTP 500)'
        502 | '<html>bad gateway</html>'           | 'Observability returned an unreadable response (HTTP 502)'
      end

      with_them do
        before do
          stub_request(:get, url).to_return(status: status, body: body)
        end

        it 'raises a response error with the status' do
          expect { get_path }.to raise_error(described_class::ResponseError, message) do |error|
            expect(error.status).to eq(status)
          end
        end
      end
    end

    it 'raises a network error without the underlying message' do
      stub_request(:get, url).to_raise(Errno::ECONNREFUSED)

      expect { get_path }
        .to raise_error(described_class::NetworkError, 'Observability request failed (Errno::ECONNREFUSED)')
    end

    it 'rejects a response over the size cap' do
      stub_const("#{described_class}::MAX_RESPONSE_BYTES", 10)
      stub_request(:get, url).to_return(json_response({ status: 'success', data: { 'keys' => { 'a' => [] } } }))

      expect { get_path }.to raise_error(described_class::NetworkError)
    end

    context 'when the path is not absolute' do
      where(path: ['//attacker.example.com/x', 'api/v1/fields/keys'])

      with_them do
        it { expect { get_path }.to raise_error(ArgumentError, 'path must be absolute') }
      end
    end

    context 'when the service URL is not a usable HTTPS URL' do
      where(service_url: ['http://tenant.gitlab-o11y.com', nil, 'https://tenant gitlab-o11y.com'])

      with_them do
        it 'raises a configuration error' do
          expect { get_path }
            .to raise_error(described_class::ConfigurationError, 'Observability is not configured for this group')
        end
      end
    end

    context 'when the user cannot read the group Observability portal' do
      let(:allowed) { false }

      it 'tracks and raises without minting a token or calling the instance', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_and_raise_exception)
          .with(an_instance_of(described_class::AccessDeniedError), user_id: user.id)
          .and_call_original

        expect { get_path }.to raise_error(described_class::AccessDeniedError)
        expect(Observability::O11yDelegatedToken).not_to have_received(:encode)
        expect(a_request(:get, url)).not_to have_been_made
      end
    end
  end

  describe '#post' do
    it 'sends the body as JSON' do
      stub_request(:post, "#{service_url}/api/v5/query_range")
        .with(body: { 'start' => 1, 'end' => 2 }, headers: { 'Content-Type' => 'application/json' })
        .to_return(json_response({ status: 'success', data: { 'type' => 'raw' } }))

      expect(client.post('/api/v5/query_range', body: { start: 1, end: 2 })).to eq('type' => 'raw')
    end

    context 'when Silent Mode is enabled' do
      before do
        stub_application_setting(silent_mode_enabled: true)
      end

      it 'raises a network error without calling the instance', :aggregate_failures do
        expect { client.post('/api/v5/query_range', body: {}) }
          .to raise_error(described_class::NetworkError,
            'Observability request failed (Gitlab::HTTP_V2::SilentModeBlockedError)')
        expect(a_request(:post, /gitlab-o11y/)).not_to have_been_made
      end
    end
  end
end
