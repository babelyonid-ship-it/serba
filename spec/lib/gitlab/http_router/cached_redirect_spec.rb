# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::HttpRouter::CachedRedirect, feature_category: :cell do
  let(:id) { 'project-1-package-file-2' }
  let(:checksum) { 'abc123' }
  let(:tags) { %w[gitlab-packages gitlab-packages-project-1] }

  subject(:cached_redirect) { described_class.new(id: id, checksum: checksum, tags: tags) }

  describe '.accepted?' do
    using RSpec::Parameterized::TableSyntax

    where(:http_method, :accept, :accepted) do
      'GET'  | 'cached-redirect'        | true
      'GET'  | 'other, cached-redirect' | true
      'GET'  | nil                      | false
      'GET'  | 'other'                  | false
      'HEAD' | 'cached-redirect'        | false
      'POST' | 'cached-redirect'        | false
    end

    with_them do
      let(:request) do
        env = Rack::MockRequest.env_for('/', method: http_method)
        env[described_class::REQUEST_HEADER] = accept if accept
        Rack::Request.new(env)
      end

      it { expect(described_class.accepted?(request)).to be(accepted) }
    end
  end

  describe '.build' do
    it 'returns nil without a checksum', :aggregate_failures do
      expect(described_class.build(id: id, checksum: nil)).to be_nil
      expect(described_class.build(id: id, checksum: '')).to be_nil
    end

    it 'returns a cached redirect with a checksum' do
      expect(described_class.build(id: id, checksum: checksum)).to be_a(described_class)
    end
  end

  describe '#initialize' do
    it 'raises for an id or a tag the router would not accept', :aggregate_failures do
      expect { described_class.new(id: 'a/b', checksum: checksum) }.to raise_error(ArgumentError)
      expect { described_class.new(id: id, checksum: checksum, tags: ['a b']) }.to raise_error(ArgumentError)
    end
  end

  describe '#key' do
    it 'is the id followed by an HMAC' do
      expect(cached_redirect.key).to match(/\Aproject-1-package-file-2-\h{64}\z/)
    end

    it 'is the same for the same file' do
      expect(cached_redirect.key).to eq(described_class.new(id: id, checksum: checksum).key)
    end

    it 'changes with the checksum, the id and db_key_base', :aggregate_failures do
      key = cached_redirect.key

      expect(described_class.new(id: id, checksum: 'def456').key).not_to eq(key)
      expect(described_class.new(id: 'project-1-package-file-3', checksum: checksum).key).not_to eq(key)

      encryption_key = instance_double(ActiveRecord::Encryption::Key, secret: 'another db_key_base')
      allow(Gitlab::Encryption::KeyProvider[:db_key_base]).to receive(:encryption_key).and_return(encryption_key)
      expect(cached_redirect.key).not_to eq(key)
    end
  end

  describe '#header_value' do
    it 'has the TTL, the key and the tags' do
      expect(cached_redirect.header_value)
        .to eq(%(ttl=2592000, key="#{cached_redirect.key}", tags="gitlab-packages gitlab-packages-project-1"))
    end
  end
end
