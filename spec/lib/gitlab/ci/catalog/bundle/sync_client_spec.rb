# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Catalog::Bundle::SyncClient, feature_category: :pipeline_composition do
  let(:base_url) { 'https://gitlab.example.com' }
  let(:list_url) { "#{base_url}/api/v4/ci/catalog/bundled_components" }
  let(:json_headers) { { 'Content-Type' => 'application/json' } }

  let(:entry) do
    { 'server_fqdn' => 'gitlab.example.com', 'full_path' => 'components/sast', 'semver' => '1.0.0', 'name' => 'sast',
      'file_sha256' => 'abc' }
  end

  subject(:client) { described_class.new(base_url: base_url) }

  describe '#list_components' do
    subject(:list_components) { client.list_components }

    it 'follows the cursor to the last page' do
      first = stub_request(:get, list_url)
        .with(query: { pagination: 'keyset', per_page: '100' })
        .to_return(body: [entry].to_json, headers: json_headers.merge('X-Next-Cursor' => 'next'))
      second = stub_request(:get, list_url)
        .with(query: { pagination: 'keyset', per_page: '100', cursor: 'next' })
        .to_return(body: [entry.merge('name' => 'other')].to_json, headers: json_headers)

      expect(list_components.pluck('name')).to eq(%w[sast other])
      expect(first).to have_been_requested.once
      expect(second).to have_been_requested.once
    end

    context 'when a later page fails' do
      before do
        stub_request(:get, list_url).with(query: { pagination: 'keyset', per_page: '100' })
          .to_return(body: [entry].to_json, headers: json_headers.merge('X-Next-Cursor' => 'next'))
        stub_request(:get, list_url).with(query: hash_including(cursor: 'next')).to_return(status: 500)
      end

      it 'raises instead of returning a partial list' do
        expect { list_components }.to raise_error(described_class::RequestError, /returned 500/)
      end
    end

    context 'when the list is rate limited' do
      before do
        stub_request(:get, list_url).with(query: hash_including({})).to_return(status: 429)
      end

      it { expect { list_components }.to raise_error(described_class::RateLimitedError) }
    end

    context 'when the body is not a list' do
      before do
        stub_request(:get, list_url).with(query: hash_including({}))
          .to_return(body: { 'message' => 'oops' }.to_json, headers: json_headers)
      end

      it { expect { list_components }.to raise_error(described_class::RequestError, /unexpected body/) }
    end

    context 'when the body is not JSON' do
      before do
        stub_request(:get, list_url).with(query: hash_including({})).to_return(body: '<html>')
      end

      it { expect { list_components }.to raise_error(described_class::RequestError, /invalid JSON/) }
    end

    context 'when the connection fails' do
      before do
        stub_request(:get, list_url).with(query: hash_including({})).to_raise(Errno::ECONNREFUSED)
      end

      it { expect { list_components }.to raise_error(described_class::RequestError) }
    end

    context 'when the list never ends' do
      before do
        stub_const("#{described_class}::MAX_LIST_PAGES", 2)
        stub_request(:get, list_url).with(query: hash_including({}))
          .to_return(body: [entry].to_json, headers: json_headers.merge('X-Next-Cursor' => 'next'))
      end

      it { expect { list_components }.to raise_error(described_class::RequestError, /more than 2 pages/) }
    end
  end

  describe '#fetch_version' do
    it 'returns the version' do
      stub_request(:get, "#{list_url}/version")
        .with(query: { server_fqdn: 'gitlab.example.com', full_path: 'components/sast', semver: '1.0.0' })
        .to_return(body: { 'name' => 'SAST', 'readme' => '# SAST' }.to_json, headers: json_headers)

      expect(client.fetch_version(server_fqdn: 'gitlab.example.com', full_path: 'components/sast', semver: '1.0.0'))
        .to eq('name' => 'SAST', 'readme' => '# SAST')
    end
  end

  describe '#fetch_component' do
    let(:query) { { server_fqdn: 'gitlab.example.com', full_path: 'components/sast', semver: '1.0.0', name: 'sast' } }

    it 'returns the component' do
      stub_request(:get, "#{list_url}/component").with(query: query)
        .to_return(body: entry.merge('content' => '{}').to_json, headers: json_headers)

      expect(client.fetch_component(**query)).to include('content' => '{}')
    end

    it 'raises when the component is not found' do
      stub_request(:get, "#{list_url}/component").with(query: query).to_return(status: 404)

      expect { client.fetch_component(**query) }.to raise_error(described_class::RequestError, /returned 404/)
    end
  end
end
