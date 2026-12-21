# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Patch::ActionCableRedisListener, feature_category: :redis do
  let(:listener_class) { ActionCable::SubscriptionAdapter::Redis::Listener }
  let(:channel) { 'action_cable_redis_listener_spec' }
  let(:connection_error) { Redis::CannotConnectError.new('Connection refused') }

  describe '.prepended' do
    let(:listener_methods) { %i[retry_connecting? ensure_listener_running when_connected resubscribe] }

    def build_listener(*defined_methods)
      Class.new do
        private

        defined_methods.each { |name| define_method(name) { nil } }
      end
    end

    it 'does not raise when the listener defines every method the patch relies on' do
      expect { build_listener(*listener_methods).prepend(described_class) }.not_to raise_error
    end

    it 'raises when the listener defines none of them', :aggregate_failures do
      expect { build_listener.prepend(described_class) }
        .to raise_error(/retry_connecting\?, #ensure_listener_running, #when_connected, #resubscribe/)
    end

    %i[retry_connecting? ensure_listener_running when_connected resubscribe].each do |missing_method|
      it "raises when the listener no longer defines #{missing_method}" do
        listener = build_listener(*(listener_methods - [missing_method]))

        expect { listener.prepend(described_class) }.to raise_error(/##{Regexp.escape(missing_method.to_s)}/)
      end
    end
  end

  describe 'reconnecting' do
    let(:adapter) { instance_double(ActionCable::SubscriptionAdapter::Redis) }
    let(:event_loop) { instance_double(ActionCable::Connection::StreamEventLoop) }
    let(:config_options) { {} }
    let(:connection_attempts) { [] }
    let(:sleeps) { [] }
    let(:restarted) { Queue.new }

    subject(:listener) { listener_class.new(adapter, config_options, event_loop) }

    before do
      allow(adapter).to receive(:redis_connection_for_subscriptions) do
        connection_attempts << true
        raise connection_error
      end

      allow(listener).to receive(:sleep) { |seconds| sleeps << seconds }
      allow(Gitlab::AppJsonLogger).to receive(:error)
      allow(ActionCable.server).to receive(:restart) { restarted << true }
    end

    def subscribe_and_wait_for_restart
      listener.add_channel(channel, -> {})

      expect(restarted.pop(timeout: 5)).to be(true)
    end

    # @note Waits for a shutdown on another thread to set its flag, so the listener can't act before it.
    def wait_until_shutting_down
      deadline = Gitlab::Metrics::System.monotonic_time + 5

      until listener.instance_variable_get(:@shutting_down)
        raise 'shutdown did not start' if Gitlab::Metrics::System.monotonic_time > deadline

        Thread.pass
      end
    end

    it 'retries on the default schedule, which is longer than the single attempt Rails makes by default',
      :aggregate_failures do
      subscribe_and_wait_for_restart

      expect(sleeps).to eq(described_class::RECONNECT_ATTEMPTS)
      expect(connection_attempts.size).to eq(described_class::RECONNECT_ATTEMPTS.size + 1)
      expect(connection_attempts.size).to be > 2
    end

    it 'logs the cause and restarts the Action Cable server once the schedule is exhausted', :aggregate_failures do
      subscribe_and_wait_for_restart

      expect(Gitlab::AppJsonLogger).to have_received(:error).once.with(
        class: listener_class.name,
        message: a_string_including('gave up reconnecting'),
        Labkit::Fields::ERROR_TYPE => 'Redis::CannotConnectError',
        Labkit::Fields::ERROR_MESSAGE => 'Connection refused'
      )
      expect(ActionCable.server).to have_received(:restart).once
    end

    context 'when cable.yml sets reconnect_attempts to a schedule' do
      let(:config_options) { { reconnect_attempts: [0.5] } }

      it 'uses that schedule instead of the default', :aggregate_failures do
        subscribe_and_wait_for_restart

        expect(sleeps).to eq([0.5])
        expect(connection_attempts.size).to eq(2)
      end
    end

    context 'when cable.yml sets reconnect_attempts to a number' do
      let(:config_options) { { reconnect_attempts: 1 } }

      it 'retries that many times without sleeping', :aggregate_failures do
        subscribe_and_wait_for_restart

        expect(sleeps).to be_empty
        expect(connection_attempts.size).to eq(2)
      end
    end

    context 'when restarting the Action Cable server fails' do
      let(:tracked) { Queue.new }

      before do
        allow(ActionCable.server).to receive(:restart).and_raise(StandardError, 'restart failed')
        allow(Gitlab::ErrorTracking).to receive(:track_exception) { |error| tracked << error }
      end

      it 'tracks the exception instead of crashing the listener thread' do
        listener.add_channel(channel, -> {})

        expect(tracked.pop(timeout: 5)).to be_a(StandardError).and have_attributes(message: 'restart failed')
      end

      context 'when the listener has already given up once' do
        before do
          listener.add_channel(channel, -> {})
          raise 'the failed restart was not tracked' unless tracked.pop(timeout: 5)
        end

        it 'lets the next subscribe start a listener that retries on a fresh schedule', :aggregate_failures do
          listener.add_channel("#{channel}_after_failed_restart", -> {})

          expect(tracked.pop(timeout: 5)).to be_a(StandardError)
          expect(sleeps).to eq(described_class::RECONNECT_ATTEMPTS * 2)
        end
      end

      context 'when the restart had already shut the listener down' do
        let(:attempts_after_restart) { Queue.new }

        before do
          allow(ActionCable.server).to receive(:restart) do
            listener.shutdown
            raise StandardError, 'restart failed'
          end

          listener.add_channel(channel, -> {})
          raise 'the failed restart was not tracked' unless tracked.pop(timeout: 5)

          allow(adapter).to receive(:redis_connection_for_subscriptions) do
            attempts_after_restart << true
            raise connection_error
          end
        end

        it 'does not let the next subscribe start a listener' do
          listener.add_channel("#{channel}_after_failed_restart", -> {})

          expect(attempts_after_restart.pop(timeout: 0.5)).to be_nil
        end
      end
    end

    context 'when logging the give-up fails' do
      let(:tracked) { Queue.new }

      before do
        allow(Gitlab::AppJsonLogger).to receive(:error).and_raise(Errno::EMFILE)
        allow(Gitlab::ErrorTracking).to receive(:track_exception) { |error| tracked << error }

        listener.add_channel(channel, -> {})
        raise 'the failed log was not tracked' unless tracked.pop(timeout: 5)
      end

      it 'lets the next subscribe start a listener that retries on a fresh schedule', :aggregate_failures do
        listener.add_channel("#{channel}_after_failed_log", -> {})

        expect(tracked.pop(timeout: 5)).to be_a(Errno::EMFILE)
        expect(sleeps).to eq(described_class::RECONNECT_ATTEMPTS * 2)
        expect(connection_attempts.size).to eq((described_class::RECONNECT_ATTEMPTS.size + 1) * 2)
        expect(ActionCable.server).not_to have_received(:restart)
      end
    end

    context 'when clients are connected while the Action Cable server restarts' do
      let(:cleaned_up_on_halted_pool) { instance_double(ActionCable::Connection::Base) }
      let(:still_registered) { instance_double(ActionCable::Connection::Base) }
      let(:halted_executor) { instance_double(Concurrent::ThreadPoolExecutor) }
      let(:halted_pool) { instance_double(ActionCable::Server::Worker, async_invoke: nil, executor: halted_executor) }
      let(:new_pool) { instance_double(ActionCable::Server::Worker) }
      let(:cleaned_up) { Queue.new }

      before do
        connections = [cleaned_up_on_halted_pool, still_registered]
        pools = [halted_pool]

        allow(ActionCable.server).to receive(:connections).and_return(connections)
        allow(ActionCable.server).to receive(:worker_pool) { pools.last }
        allow(new_pool).to receive(:async_invoke) { |connection, _method| cleaned_up << connection }
        allow(ActionCable.server).to receive(:restart) do
          pools << new_pool
          restarted << true
        end
        allow(halted_executor).to receive(:wait_for_termination) do
          connections.delete(cleaned_up_on_halted_pool)
          true
        end
      end

      it 'waits for the halted pool, then runs the remaining cleanups on the new pool', :aggregate_failures do
        subscribe_and_wait_for_restart

        expect(cleaned_up.pop(timeout: 5)).to be(still_registered)
        expect(cleaned_up.pop(timeout: 0.5)).to be_nil
        expect(halted_executor).to have_received(:wait_for_termination).with(described_class::HALTED_POOL_TIMEOUT_S)
        expect(new_pool).to have_received(:async_invoke).with(still_registered, :handle_close)
        expect(halted_pool).not_to have_received(:async_invoke)
      end

      context 'when a client reconnects while the halted pool finishes its cleanups' do
        let(:reconnected) { instance_double(ActionCable::Connection::Base) }

        before do
          allow(halted_executor).to receive(:wait_for_termination) do
            ActionCable.server.connections.delete(cleaned_up_on_halted_pool)
            ActionCable.server.connections << reconnected
            true
          end
        end

        it 'does not run the cleanup for the new connection', :aggregate_failures do
          subscribe_and_wait_for_restart

          expect(cleaned_up.pop(timeout: 5)).to be(still_registered)
          expect(cleaned_up.pop(timeout: 0.5)).to be_nil
          expect(new_pool).not_to have_received(:async_invoke).with(reconnected, :handle_close)
        end
      end
    end

    context 'when a channel is subscribed while the Action Cable server restarts' do
      before do
        allow(ActionCable.server).to receive(:restart) do
          listener.add_channel("#{channel}_during_restart", -> {}) if restarted.empty?
          restarted << true
        end
      end

      it 'does not start another listener thread, which would restart the server again', :aggregate_failures do
        subscribe_and_wait_for_restart

        expect(restarted.pop(timeout: 0.5)).to be_nil
        expect(connection_attempts.size).to eq(described_class::RECONNECT_ATTEMPTS.size + 1)
      end
    end

    context 'when the listener is shut down while it is connecting' do
      let(:connecting) { Queue.new }
      let(:resume) { Queue.new }
      let(:shutdown) { Thread.new { listener.shutdown } }

      before do
        allow(adapter).to receive(:redis_connection_for_subscriptions) do
          connection_attempts << true
          connecting << true
          resume.pop(timeout: 5)
          raise connection_error
        end

        listener.add_channel(channel, -> {})
        raise 'the listener did not try to connect' unless connecting.pop(timeout: 5)

        shutdown
        wait_until_shutting_down
      end

      it 'stops retrying without sleeping, so shutdown returns without restarting the server', :aggregate_failures do
        resume << true

        expect(shutdown.join(5)).to be(shutdown)
        expect(sleeps).to be_empty
        expect(connection_attempts.size).to eq(1)
        expect(ActionCable.server).not_to have_received(:restart)
      end

      it 'waits for the listener thread to stop before it returns', :aggregate_failures do
        returned_while_connecting = shutdown.join(0.1)
        resume << true

        expect(returned_while_connecting).to be_nil
        expect(shutdown.join(5)).to be(shutdown)
      end
    end

    context 'when the listener is shut down while it is retrying' do
      let(:sleeping) { Queue.new }
      let(:resume) { Queue.new }
      let(:shutdown) { Thread.new { listener.shutdown } }

      before do
        allow(listener).to receive(:sleep) do |seconds|
          sleeps << seconds

          if sleeps.one?
            sleeping << true
            resume.pop(timeout: 5)
          end
        end

        listener.add_channel(channel, -> {})
        raise 'the listener did not sleep before retrying' unless sleeping.pop(timeout: 5)

        shutdown
        wait_until_shutting_down
      end

      it 'stops retrying, so shutdown returns without restarting the server', :aggregate_failures do
        resume << true

        expect(shutdown.join(5)).to be(shutdown)
        expect(connection_attempts.size).to eq(1)
        expect(ActionCable.server).not_to have_received(:restart)
      end
    end

    context 'when the listener is shut down after it gave up, before it restarts the server' do
      let(:shutdowns) { Queue.new }

      before do
        allow(Gitlab::AppJsonLogger).to receive(:error) do
          shutdowns << Thread.new { listener.shutdown }
          wait_until_shutting_down
        end
      end

      it 'keeps the thread for shutdown to wait on and does not restart the server', :aggregate_failures do
        listener.add_channel(channel, -> {})
        shutdown = shutdowns.pop(timeout: 5)

        expect(shutdown.join(5)).to be(shutdown)
        expect(ActionCable.server).not_to have_received(:restart)
      end
    end
  end

  describe 'with Redis' do
    let(:pubsub) { ActionCable.server.pubsub }
    let(:received) { Queue.new }
    let(:confirmed) { Queue.new }

    before do
      stub_const("#{described_class}::RECONNECT_ATTEMPTS", [0.01] * 5)

      ActionCable.server.restart
    end

    after do
      ActionCable.server.restart
    end

    def pubsub_client_ids
      Gitlab::Redis::ActionCable.with do |redis|
        redis.call('CLIENT', 'LIST', 'TYPE', 'pubsub').scan(/\bid=(\d+)/).flatten
      end
    end

    def kill_clients(ids)
      Gitlab::Redis::ActionCable.with do |redis|
        ids.each { |id| redis.call('CLIENT', 'KILL', 'ID', id) }
      end
    end

    context 'when a subscribed listener loses its connection and Redis stays down for more than one attempt' do
      let(:attempts) { [] }
      let(:listener_ids) { [] }

      before do
        ids_before = pubsub_client_ids
        pubsub.subscribe(channel, ->(message) { received << message }, -> { confirmed << true })
        raise 'subscription was not confirmed' unless confirmed.pop(timeout: 5)

        listener_ids.concat(pubsub_client_ids - ids_before)
        raise 'no pubsub client found for the listener' if listener_ids.empty?

        allow(pubsub).to receive(:redis_connection_for_subscriptions).and_wrap_original do |original|
          attempts << true
          raise connection_error if attempts.size <= 3

          original.call
        end
      end

      it 'resubscribes existing channels', :aggregate_failures do
        kill_clients(listener_ids)

        delivered = 50.times.any? do
          ActionCable.server.broadcast(channel, 'hello')
          received.pop(timeout: 0.2)
        end

        expect(delivered).to be(true)
        expect(attempts.size).to be > 3
      end
    end

    context 'when the listener gives up because Redis stays down past the schedule' do
      before do
        stub_const("#{described_class}::RECONNECT_ATTEMPTS", [0.01])
        restarted = Queue.new

        allow(Gitlab::AppJsonLogger).to receive(:error)
        allow(pubsub).to receive(:redis_connection_for_subscriptions).and_raise(connection_error)
        allow(ActionCable.server).to receive(:restart).and_wrap_original do |original|
          original.call.tap { restarted << true }
        end

        pubsub.subscribe(channel, ->(message) { received << message }, -> {})
        raise 'Action Cable server was not restarted' unless restarted.pop(timeout: 5)

        ActionCable.server.pubsub.subscribe(channel, ->(message) { received << message }, -> { confirmed << true })
        raise 'subscription on the new adapter was not confirmed' unless confirmed.pop(timeout: 5)
      end

      it 'restarts the Action Cable server instead of leaving a dead listener', :aggregate_failures do
        ActionCable.server.broadcast(channel, 'hello')

        expect(ActionCable.server.pubsub).not_to equal(pubsub)
        expect(received.pop(timeout: 5)).to be_present
      end
    end

    context 'when restarting the Action Cable server fails after a subscribed listener gave up' do
      let(:tracked) { Queue.new }
      let(:restart_failures) { [StandardError.new('restart failed')] }
      let(:redis_down) { [true] }

      before do
        stub_const("#{described_class}::RECONNECT_ATTEMPTS", [0.01])

        allow(Gitlab::AppJsonLogger).to receive(:error)
        allow(Gitlab::ErrorTracking).to receive(:track_exception) { |error| tracked << error }
        # Only the first restart fails, so the restart in the outer after hook still works
        allow(ActionCable.server).to receive(:restart).and_wrap_original do |original|
          restart_failures.empty? ? original.call : raise(restart_failures.shift)
        end

        ids_before = pubsub_client_ids
        pubsub.subscribe(channel, ->(message) { received << message }, -> { confirmed << true })
        raise 'subscription was not confirmed' unless confirmed.pop(timeout: 5)

        listener_ids = pubsub_client_ids - ids_before
        raise 'no pubsub client found for the listener' if listener_ids.empty?

        allow(pubsub).to receive(:redis_connection_for_subscriptions).and_wrap_original do |original|
          raise connection_error if redis_down.any?

          original.call
        end

        kill_clients(listener_ids)
        raise 'the failed restart was not tracked' unless tracked.pop(timeout: 5)

        redis_down.clear
      end

      it 'subscribes the existing channels again on the next listener' do
        pubsub.subscribe("#{channel}_after_failed_restart", ->(_message) {}, -> {})

        delivered = 50.times.any? do
          ActionCable.server.broadcast(channel, 'hello')
          received.pop(timeout: 0.2)
        end

        expect(delivered).to be(true)
      end
    end
  end
end
