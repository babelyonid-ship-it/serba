# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::EventStore::Subscription, :clean_gitlab_redis_queues_metadata, feature_category: :shared do
  let(:worker) do
    stub_const('EventSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber

        def handle_event(event)
          event.data
        end
      end
    end
  end

  let(:event_klass) { stub_const('TestEvent', Class.new(Gitlab::EventStore::Event)) }
  let(:event) { event_klass.new(data: data) }

  let(:delay) { nil }
  let(:condition) { nil }
  let(:group_size) { nil }

  subject(:subscription) { described_class.new(worker, condition, delay, group_size) }

  before do
    event_klass.class_eval do
      def schema
        {
          'required' => %w[name id],
          'type' => 'object',
          'properties' => {
            'name' => { 'type' => 'string' },
            'id' => { 'type' => 'integer' }
          }
        }
      end
    end
  end

  describe '#consume_event' do
    let(:event) { event_klass.new(data: { name: 'Bob', id: 123 }) }

    subject(:consume_event) { subscription.consume_event(event) }

    it { is_expected.to be_present }

    it 'triggers the execution of the worker' do
      expect(worker).to receive(:perform_async)

      consume_event
    end

    describe 'IP address of the publisher' do
      let(:ip_address) { '203.0.113.7' }

      subject(:consume_event) { Gitlab::IpAddressState.with(ip_address) { subscription.consume_event(event) } }

      it 'is not forwarded to a worker that does not ask for it' do
        consume_event

        expect(worker.jobs.last).not_to have_key('ip_address_state')
      end

      context 'when the worker asks for it' do
        let(:forward) { true }

        before do
          forward_value = forward
          worker.define_singleton_method(:forward_ip_address_state?) { |_event| forward_value }
        end

        it 'is forwarded' do
          consume_event

          expect(worker.jobs.last).to include('ip_address_state' => ip_address)
        end

        context 'with a delay' do
          let(:delay) { 1.minute }

          it 'is forwarded' do
            consume_event

            expect(worker.jobs.last).to include('ip_address_state' => ip_address)
          end
        end

        context 'when the worker declines it for the event' do
          let(:forward) { false }

          it 'is not forwarded' do
            consume_event

            expect(worker.jobs.last).not_to have_key('ip_address_state')
          end
        end

        context 'when the publisher has no IP' do
          let(:ip_address) { nil }

          it 'is not forwarded' do
            consume_event

            expect(worker.jobs.last).not_to have_key('ip_address_state')
          end
        end
      end
    end

    it 'counts the event as enqueued for the subscriber' do
      expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
        .with(event_class: event_klass, subscriber: worker, status: 'enqueued', events_count: 1)

      consume_event
    end

    context 'when a client middleware does not push the job' do
      before do
        allow(worker).to receive(:perform_async).and_return(nil)
      end

      it 'counts the event as not pushed' do
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'not_pushed', events_count: 1)

        consume_event
      end
    end

    context 'when the condition is not met' do
      let(:condition) { ->(_event) { false } }

      it 'counts the event as filtered without enqueuing it', :aggregate_failures do
        expect(worker).not_to receive(:perform_async)
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'filtered', events_count: 1)

        expect(consume_event).to be_nil
      end
    end

    context 'when enqueuing fails' do
      before do
        allow(worker).to receive(:perform_async).and_raise(StandardError, 'enqueue failed')
      end

      it 'counts the event as failed' do
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'failed', events_count: 1)

        expect { consume_event }.to raise_error(StandardError, 'enqueue failed')
      end
    end

    context 'when event is invalid' do
      let(:event) { event_klass.new(data: { name: 'Bob' }) }

      it 'raises InvalidEvent error' do
        expect { consume_event }.to raise_error(Gitlab::EventStore::InvalidEvent)
      end
    end

    context 'with delayed dispatching of event' do
      let(:delay) { 1.minute }

      it { is_expected.to be_present }

      it 'dispatches the events to the worker with batch parameters and delay' do
        expect(worker).to receive(:perform_in)

        consume_event
      end
    end

    context 'when event data has nested hashes' do
      let(:event) { event_klass.new(data: { name: 'Bob', id: 123, details: { list: [{ key: 'value' }] } }) }

      it 'passes plain hashes to the worker' do
        expect(worker).to receive(:perform_async) do |_event_class, args|
          expect(args).to eq('name' => 'Bob', 'id' => 123, 'details' => { 'list' => [{ 'key' => 'value' }] })
          expect(args).to be_instance_of(Hash)
          expect(args['details']).to be_instance_of(Hash)
          expect(args['details']['list'].first).to be_instance_of(Hash)
        end

        consume_event
      end
    end
  end

  describe '#consume_events' do
    let(:event1) { event_klass.new(data: { name: 'Bob', id: 123 }) }
    let(:event2) { event_klass.new(data: { name: 'Alice', id: 456 }) }
    let(:event3) { event_klass.new(data: { name: 'Eva', id: 789 }) }

    let(:group_size) { 3 }
    let(:events) { [event1, event2, event3] }
    let(:serialized_data) { events.map(&:data).map(&:deep_stringify_keys) }

    subject(:consume_events) { subscription.consume_events(events) }

    context 'with invalid events' do
      let(:events) { [event1, invalid_event] }

      context 'when event is invalid' do
        let(:invalid_event) { stub_const('TestEvent', Class.new { attr_reader :data }).new }

        it 'raises InvalidEvent error' do
          expect { consume_events }.to raise_error(Gitlab::EventStore::InvalidEvent)
        end
      end

      context 'when one of the events is a different event' do
        let(:invalid_event_klass) { stub_const('DifferentEvent', Class.new(Gitlab::EventStore::Event)) }
        let(:invalid_event) { invalid_event_klass.new(data: {}) }

        before do
          invalid_event_klass.class_eval do
            def schema
              {
                'type' => 'object',
                'properties' => {}
              }
            end
          end
        end

        it 'raises InvalidEvent error' do
          expect { consume_events }.to raise_error(Gitlab::EventStore::InvalidEvent)
        end
      end
    end

    context 'when grouped events size is more than batch scheduling size' do
      let(:group_size) { 2 }

      before do
        stub_const("#{described_class}::SCHEDULING_BATCH_SIZE", 1)
      end

      it 'dispatches the events to the worker with batch parameters' do
        expect(worker).to receive(:bulk_perform_in).with(
          1.second,
          [['TestEvent', serialized_data.take(2)], ['TestEvent', serialized_data.drop(2)]],
          batch_size: 1,
          batch_delay: 10.seconds
        )

        consume_events
      end

      context 'with delayed dispatching of event' do
        let(:delay) { 1.minute }

        it 'dispatches the events to the worker with batch parameters and delay' do
          expect(worker).to receive(:bulk_perform_in).with(
            1.minute,
            [['TestEvent', serialized_data.take(2)], ['TestEvent', serialized_data.drop(2)]],
            batch_size: 1,
            batch_delay: 10.seconds
          )

          consume_events
        end
      end
    end

    context 'when the condition matches some of the events' do
      let(:condition) { ->(event) { event.data[:name] != 'Eva' } }

      before do
        allow(worker).to receive(:bulk_perform_async).and_return(['jid'])
      end

      it 'counts the matched events as enqueued and the rest as filtered' do
        allow(Gitlab::EventStore::Metrics).to receive(:count_dispatch)

        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'filtered', events_count: 1)
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'enqueued', events_count: 2)

        consume_events
      end
    end

    context 'when a client middleware does not push one of the grouped jobs' do
      let(:group_size) { 2 }

      before do
        allow(worker).to receive(:bulk_perform_async).and_return(['jid', nil])
      end

      it 'counts the events in that group as not pushed' do
        allow(Gitlab::EventStore::Metrics).to receive(:count_dispatch)

        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'enqueued', events_count: 2)
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'not_pushed', events_count: 1)

        consume_events
      end
    end

    context 'when enqueuing fails' do
      before do
        allow(worker).to receive(:bulk_perform_async).and_raise(StandardError, 'enqueue failed')
      end

      it 'counts every event as failed' do
        expect(Gitlab::EventStore::Metrics).to receive(:count_dispatch)
          .with(event_class: event_klass, subscriber: worker, status: 'failed', events_count: 3)

        expect { consume_events }.to raise_error(StandardError, 'enqueue failed')
      end
    end

    context 'when subscription has grouped dispatching of events' do
      let(:group_size) { 2 }

      it 'dispatches the events to the worker in group' do
        expect(worker).to receive(:bulk_perform_async).once.with([
          ['TestEvent', serialized_data.take(2)],
          ['TestEvent', serialized_data.drop(2)]
        ])

        consume_events
      end
    end

    context 'when subscription has delayed dispatching of event' do
      let(:delay) { 1.minute }

      it 'dispatches the events to the worker after some time' do
        expect(worker).to receive(:bulk_perform_in).with(1.minute, [['TestEvent', serialized_data]])

        consume_events
      end
    end

    context 'when event data has nested hashes' do
      let(:events) { [event_klass.new(data: { name: 'Bob', id: 123, details: { key: 'value' } })] }

      it 'passes plain hashes to the worker' do
        expect(worker).to receive(:bulk_perform_async) do |args|
          data = args.first.last.first

          expect(data).to eq('name' => 'Bob', 'id' => 123, 'details' => { 'key' => 'value' })
          expect(data['details']).to be_instance_of(Hash)
        end

        consume_events
      end
    end
  end
end
