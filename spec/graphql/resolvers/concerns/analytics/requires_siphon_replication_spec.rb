# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Analytics::RequiresSiphonReplication, feature_category: :value_stream_management do
  let(:resolver) do
    base_resolver_class = Class.new do
      include Gitlab::Graphql::Authorize::AuthorizeResource

      def ready?(**_args)
        :ready
      end
    end

    Class.new(base_resolver_class) { include Analytics::RequiresSiphonReplication }.new
  end

  describe '#ready?' do
    subject(:ready) { resolver.ready? }

    shared_examples 'a resource not available error' do |message, code|
      it 'raises an error with a stable code' do
        expect { ready }.to raise_error(Gitlab::Graphql::Errors::ResourceNotAvailable, message) do |error|
          expect(error.extensions).to eq(code: code)
        end
      end
    end

    context 'when ClickHouse is not configured' do
      before do
        allow(Gitlab::ClickHouse).to receive(:configured?).and_return(false)
      end

      it_behaves_like 'a resource not available error',
        'ClickHouse is not configured on this instance.', 'CLICKHOUSE_NOT_CONFIGURED'
    end

    context 'when ClickHouse is configured' do
      before do
        allow(Gitlab::ClickHouse).to receive(:configured?).and_return(true)
      end

      context 'when Siphon replication is enabled' do
        before do
          allow(Gitlab::ClickHouse).to receive(:siphon_enabled?).and_return(true)
        end

        it { is_expected.to eq(:ready) }
      end

      context 'when Siphon replication is disabled' do
        before do
          allow(Gitlab::ClickHouse).to receive(:siphon_enabled?).and_return(false)
        end

        it_behaves_like 'a resource not available error',
          'Siphon replication is not enabled on this instance.', 'SIPHON_REPLICATION_DISABLED'
      end

      context 'when the Siphon probe fails' do
        let(:probe_error) { ClickHouse::Client::Error.new('connection refused') }

        before do
          allow(Gitlab::ClickHouse).to receive(:siphon_enabled?).and_raise(probe_error)
        end

        it_behaves_like 'a resource not available error',
          'Siphon replication is not enabled on this instance.', 'SIPHON_REPLICATION_DISABLED'

        it 'logs the probe error' do
          expect(Gitlab::ErrorTracking).to receive(:log_exception).with(probe_error)

          expect { ready }.to raise_error(Gitlab::Graphql::Errors::ResourceNotAvailable)
        end
      end
    end
  end
end
