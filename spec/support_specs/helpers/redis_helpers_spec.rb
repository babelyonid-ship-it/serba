# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RedisHelpers, feature_category: :tooling do
  describe '.flush_for_suite' do
    subject(:flush_for_suite) { described_class.flush_for_suite(instance_class) }

    let(:redis) { instance_double(::Redis) }
    let(:instance_class) { class_double(Gitlab::Redis::RateLimiting, store_name: 'RateLimiting') }
    let(:timeout) { ::Redis::CannotConnectError.new('Connection timed out - user specified timeout: 0.5s') }
    let(:node_unreachable) { ::RedisClient::CannotConnectError.new(timeout.message) }
    let(:node_timeout) { cluster_error('rediscluster:7003' => node_unreachable) }

    def cluster_error(node_errors)
      ::Redis::Cluster::Client.translate_error!(::RedisClient::Cluster::ErrorCollection.with_errors(node_errors))
    rescue ::Redis::Cluster::CommandErrorCollection => e
      e
    end

    before do
      allow(instance_class).to receive(:with).and_yield(redis)
      allow(described_class).to receive(:sleep)
      allow(described_class).to receive(:warn)
    end

    context 'when the flush succeeds' do
      it 'flushes once', :aggregate_failures do
        allow(redis).to receive(:flushdb).and_return('OK')

        flush_for_suite

        expect(redis).to have_received(:flushdb).once
        expect(described_class).not_to have_received(:sleep)
      end
    end

    context 'when a cluster node cannot be reached at first' do
      it 'retries the flush', :aggregate_failures do
        calls = 0
        allow(redis).to receive(:flushdb) do
          calls += 1
          raise node_timeout if calls == 1

          'OK'
        end

        flush_for_suite

        expect(redis).to have_received(:flushdb).twice
        expect(described_class).to have_received(:sleep).with(1).once
        expect(described_class).to have_received(:warn)
          .with(a_string_including('Flushing RateLimiting Redis failed on attempt 1 of 3', 'rediscluster:7003'))
      end
    end

    context 'when a standalone Redis cannot be reached at first' do
      it 'retries the flush' do
        calls = 0
        allow(redis).to receive(:flushdb) do
          calls += 1
          raise timeout if calls == 1

          'OK'
        end

        flush_for_suite

        expect(redis).to have_received(:flushdb).twice
      end
    end

    context 'when the cluster information cannot be fetched at first' do
      it 'retries the flush' do
        calls = 0
        allow(redis).to receive(:flushdb) do
          calls += 1
          raise ::Redis::Cluster::InitialSetupError, 'Redis client could not fetch cluster information' if calls == 1

          'OK'
        end

        flush_for_suite

        expect(redis).to have_received(:flushdb).twice
      end
    end

    context 'when the node stays unreachable' do
      it 'raises the last error after the last attempt', :aggregate_failures do
        allow(redis).to receive(:flushdb).and_raise(node_timeout)

        expect { flush_for_suite }.to raise_error(::Redis::Cluster::CommandErrorCollection)

        expect(redis).to have_received(:flushdb).exactly(RedisHelpers::SUITE_FLUSH_ATTEMPTS).times
        expect(described_class).to have_received(:sleep).twice
        expect(described_class).to have_received(:sleep).with(1).once
        expect(described_class).to have_received(:sleep).with(2).once
        expect(described_class).to have_received(:warn).twice
      end
    end

    context 'when the error is not a connection error' do
      it 'raises it without retrying', :aggregate_failures do
        allow(redis).to receive(:flushdb).and_raise(::Redis::CommandError, 'ERR unknown command')

        expect { flush_for_suite }.to raise_error(::Redis::CommandError)

        expect(redis).to have_received(:flushdb).once
        expect(described_class).not_to have_received(:sleep)
      end
    end

    context 'when another cluster node replies with a command error' do
      let(:node_errors) do
        cluster_error(
          'rediscluster:7003' => node_unreachable,
          'rediscluster:7002' => ::RedisClient::CommandError.parse('ERR unknown command')
        )
      end

      it 'raises without retrying', :aggregate_failures do
        allow(redis).to receive(:flushdb).and_raise(node_errors)

        expect { flush_for_suite }.to raise_error(::Redis::Cluster::CommandErrorCollection)

        expect(redis).to have_received(:flushdb).once
        expect(described_class).not_to have_received(:sleep)
      end
    end

    context 'when a cluster node times out writing at first' do
      let(:node_write_timeout) do
        cluster_error('rediscluster:7003' => ::RedisClient::WriteTimeoutError.new('Waited 1 seconds'))
      end

      it 'retries the flush' do
        calls = 0
        allow(redis).to receive(:flushdb) do
          calls += 1
          raise node_write_timeout if calls == 1

          'OK'
        end

        flush_for_suite

        expect(redis).to have_received(:flushdb).twice
      end
    end
  end
end
