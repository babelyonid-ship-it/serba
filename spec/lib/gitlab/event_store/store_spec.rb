# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::EventStore::Store, feature_category: :shared do
  let(:event_klass) { stub_const('TestEvent', Class.new(Gitlab::EventStore::Event)) }
  let(:event) { event_klass.new(data: data) }
  let(:another_event_klass) { stub_const('TestAnotherEvent', Class.new(Gitlab::EventStore::Event)) }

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

  let(:another_worker) do
    stub_const('AnotherEventSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber
      end
    end
  end

  let(:unrelated_worker) do
    stub_const('UnrelatedEventSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber
      end
    end
  end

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

  describe '#subscribe' do
    it 'subscribes a worker to an event' do
      store = described_class.new do |s|
        s.subscribe worker, to: event_klass
      end

      subscriptions = store.subscriptions[event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker)
    end

    it 'subscribes multiple workers to an event' do
      store = described_class.new do |s|
        s.subscribe worker, to: event_klass
        s.subscribe another_worker, to: event_klass
      end

      subscriptions = store.subscriptions[event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker, another_worker)
    end

    it 'subscribes a worker to multiple events is separate calls' do
      store = described_class.new do |s|
        s.subscribe worker, to: event_klass
        s.subscribe worker, to: another_event_klass
      end

      subscriptions = store.subscriptions[event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker)

      subscriptions = store.subscriptions[another_event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker)
    end

    it 'subscribes a worker to multiple events in a single call' do
      store = described_class.new do |s|
        s.subscribe worker, to: [event_klass, another_event_klass]
      end

      subscriptions = store.subscriptions[event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker)

      subscriptions = store.subscriptions[another_event_klass]
      expect(subscriptions.map(&:worker)).to contain_exactly(worker)
    end

    it 'subscribes a worker to an event with condition' do
      store = described_class.new do |s|
        s.subscribe worker, to: event_klass, if: ->(event) { event.data[:name] == 'Alice' }
      end

      subscriptions = store.subscriptions[event_klass]

      expect(subscriptions.size).to eq(1)

      subscription = subscriptions.first
      expect(subscription).to be_an_instance_of(Gitlab::EventStore::Subscription)
      expect(subscription.worker).to eq(worker)
      expect(subscription.condition.call(double(data: { name: 'Bob' }))).to be(false)
      expect(subscription.condition.call(double(data: { name: 'Alice' }))).to be(true)
    end

    it 'refuses the subscription if the target is not an Event object' do
      expect do
        described_class.new do |s|
          s.subscribe worker, to: Integer
        end
      end.to raise_error(
        Gitlab::EventStore::Error,
        /Event being subscribed to is not a subclass of Gitlab::EventStore::Event/)
    end

    it 'refuses the subscription if the subscriber is not a worker' do
      expect do
        described_class.new do |s|
          s.subscribe double, to: event_klass
        end
      end.to raise_error(
        Gitlab::EventStore::Error,
        /Subscriber is not an ApplicationWorker/)
    end
  end

  describe '#publish' do
    let(:data) { { name: 'Bob', id: 123 } }
    let(:serialized_data) { data.deep_stringify_keys }

    context 'when event has a subscribed worker' do
      let(:store) do
        described_class.new do |store|
          store.subscribe worker, to: event_klass
          store.subscribe another_worker, to: another_event_klass
        end
      end

      it 'dispatches the event to the subscribed worker' do
        expect(worker).to receive(:perform_async).with('TestEvent', serialized_data)
        expect(another_worker).not_to receive(:perform_async)

        store.publish(event)
      end

      it 'records the publish metrics' do
        expect(Gitlab::EventStore::Metrics).to receive(:observe_publish)
          .with(event_class: event_klass, events_count: 1, duration_s: kind_of(Float))

        store.publish(event)
      end

      it 'does not raise any Sidekiq warning' do
        logger = instance_double(Logger, info: nil, warn: nil)
        allow(Sidekiq).to receive(:logger).and_return(logger)
        expect(logger).not_to receive(:warn).with(/do not serialize to JSON safely/)
        expect(worker).to receive(:perform_async).with('TestEvent', serialized_data).and_call_original

        store.publish(event)
      end

      it 'refuses publishing a CloudEvent' do
        cloud_event = double(instance_of?: true)
        allow(cloud_event).to receive(:instance_of?).with(Gitlab::EventStore::CloudEvent).and_return(true)
        allow(cloud_event).to receive(:is_a?).with(Gitlab::EventStore::Event).and_return(true)

        store = described_class.new do |s|
          s.subscribe worker, to: event_klass
        end

        expect { store.publish(cloud_event) }
          .to raise_error(
            Gitlab::EventStore::InvalidEvent,
            /Event being published is an instance of GitLab::EventStore::CloudEvent/
          )
      end

      context 'when other workers subscribe to the same event' do
        let(:store) do
          described_class.new do |store|
            store.subscribe worker, to: event_klass
            store.subscribe another_worker, to: event_klass
            store.subscribe unrelated_worker, to: another_event_klass
          end
        end

        it 'dispatches the event to each subscribed worker' do
          expect(worker).to receive(:perform_async).with('TestEvent', serialized_data)
          expect(another_worker).to receive(:perform_async).with('TestEvent', serialized_data)
          expect(unrelated_worker).not_to receive(:perform_async)

          store.publish(event)
        end

        context 'when recording a dispatch metric raises' do
          let(:counter) { instance_double(Prometheus::Client::Counter) }

          before do
            allow(Gitlab::Metrics).to receive(:counter).and_call_original
            allow(Gitlab::Metrics).to receive(:counter)
              .with(:gitlab_event_store_dispatches_total, anything).and_return(counter)
            allow(counter).to receive(:increment).and_raise(StandardError, 'metrics file unavailable')
            # Outside development and test, tracked errors are not raised.
            allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
          end

          it 'still dispatches the event to every subscribed worker' do
            expect(worker).to receive(:perform_async).with('TestEvent', serialized_data)
            expect(another_worker).to receive(:perform_async).with('TestEvent', serialized_data)

            store.publish(event)
          end
        end
      end

      context 'when an error is raised' do
        before do
          allow(worker).to receive(:perform_async).and_raise(NoMethodError, 'the error message')
        end

        it 'is rescued and tracked' do
          expect(Gitlab::ErrorTracking)
            .to receive(:track_and_raise_for_dev_exception)
            .with(kind_of(NoMethodError), event_class: event.class.name, event_data: event.data)
            .and_call_original

          expect { store.publish(event) }.to raise_error(NoMethodError, 'the error message')
        end
      end

      it 'raises and tracks an error when event is published inside a database transaction' do
        expect(Gitlab::ErrorTracking)
          .to receive(:track_and_raise_for_dev_exception)
          .at_least(:once)
          .and_call_original

        expect do
          ApplicationRecord.transaction do
            store.publish(event)
          end
        end.to raise_error(Sidekiq::Worker::EnqueueFromTransactionError)
      end

      it 'refuses publishing if the target is not an Event object' do
        expect { store.publish(Object.new) }
          .to raise_error(
            Gitlab::EventStore::Error,
            /Event being published is not an instance of Gitlab::EventStore::Event/)
      end
    end

    context 'when event has subscribed workers with condition' do
      let(:store) do
        described_class.new do |s|
          s.subscribe worker, to: event_klass, if: ->(event) { event.data[:name] == 'Bob' }
          s.subscribe another_worker, to: event_klass, if: ->(event) { event.data[:name] == 'Alice' }
        end
      end

      it 'dispatches the event to the workers satisfying the condition' do
        expect(worker).to receive(:perform_async).with('TestEvent', serialized_data)
        expect(another_worker).not_to receive(:perform_async)

        store.publish(event)
      end
    end

    context 'when subscription has delayed dispatching of event' do
      let(:store) do
        described_class.new do |s|
          s.subscribe worker, to: event_klass, delay: 1.minute
        end
      end

      it 'dispatches the event to the worker after some time' do
        expect(worker).to receive(:perform_in).with(1.minute, 'TestEvent', serialized_data)

        store.publish(event)
      end
    end

    context 'when the event does not have any subscribers' do
      let(:store) do
        described_class.new do |s|
          s.subscribe unrelated_worker, to: another_event_klass
        end
      end

      it 'returns successfully' do
        expect { store.publish(event) }.not_to raise_error
      end

      it 'does not dispatch the event to another subscription' do
        expect(unrelated_worker).not_to receive(:perform_async)

        store.publish(event)
      end

      it 'still counts the event as published' do
        expect(Gitlab::EventStore::Metrics).to receive(:observe_publish)
          .with(event_class: event_klass, events_count: 1, duration_s: kind_of(Float))

        store.publish(event)
      end
    end
  end

  describe '#publish_group' do
    let(:event1) { event_klass.new(data: { name: 'Bob', id: 123 }) }
    let(:event2) { event_klass.new(data: { name: 'Alice', id: 456 }) }
    let(:event3) { event_klass.new(data: { name: 'Eva', id: 789 }) }

    let(:group_size) { 3 }
    let(:events) { [event1, event2, event3] }
    let(:serialized_data) { events.map(&:data).map(&:deep_stringify_keys) }

    let(:store) do
      described_class.new do |s|
        s.subscribe worker, to: event_klass, group_size: group_size
      end
    end

    subject { store.publish_group(events) }

    context 'with valid events' do
      it 'calls consume_events of subscription' do
        expect(store.subscriptions[event_klass].first).to receive(:consume_events).with(events)

        subject
      end

      it 'records the publish metrics for every event in the group' do
        expect(Gitlab::EventStore::Metrics).to receive(:observe_publish)
          .with(event_class: event_klass, events_count: 3, duration_s: kind_of(Float))

        subject
      end
    end

    context 'with no events' do
      let(:events) { [] }

      it 'neither dispatches nor records metrics' do
        expect(store.subscriptions[event_klass].first).not_to receive(:consume_events)
        expect(Gitlab::EventStore::Metrics).not_to receive(:observe_publish)

        subject
      end
    end

    context 'when there is invalid event' do
      let(:events) { [event1, invalid_event] }

      context 'when event is invalid' do
        let(:invalid_event) { stub_const('TestEvent', {}) }

        it 'raises InvalidEvent error' do
          expect { subject }.to raise_error(Gitlab::EventStore::InvalidEvent)
        end
      end

      context 'when one of the events is a different event' do
        let(:invalid_event) { stub_const('DifferentEvent', Class.new(Gitlab::EventStore::Event)) }

        it 'raises InvalidEvent error' do
          expect { subject }.to raise_error(Gitlab::EventStore::InvalidEvent)
        end
      end
    end
  end

  describe 'subscriber' do
    let(:data) { { name: 'Bob', id: 123 } }
    let(:event_data) { data }
    let(:event_name) { event.class.name }
    let(:worker_instance) { worker.new }

    subject { worker_instance.perform(event_name, event_data) }

    it 'is a Sidekiq worker' do
      expect(worker_instance).to be_a(ApplicationWorker)
    end

    it 'handles the event' do
      expect(worker_instance).to receive(:handle_event).with(instance_of(event.class))

      expect_any_instance_of(event.class) do |event|
        expect(event).to receive(:data).and_return(event_data)
      end

      subject
    end

    it 'counts the handled event' do
      expect(Gitlab::EventStore::Metrics).to receive(:count_handled)
        .with(event_name: 'TestEvent', subscriber: worker, events_count: 1)

      subject
    end

    context 'when handling the event raises' do
      before do
        allow(worker_instance).to receive(:handle_event).and_raise(StandardError, 'handler failed')
      end

      it 'does not count the event as handled' do
        expect(Gitlab::EventStore::Metrics).not_to receive(:count_handled)

        expect { subject }.to raise_error(StandardError, 'handler failed')
      end
    end

    context 'when the event name does not exist' do
      let(:event_name) { 'UnknownClass' }

      it 'raises an error' do
        expect { subject }.to raise_error(Gitlab::EventStore::InvalidEvent)
      end
    end

    context 'when the worker does not define handle_event method' do
      let(:worker_instance) { another_worker.new }

      it 'raises an error' do
        expect { subject }.to raise_error(NotImplementedError)
      end
    end

    context 'when there are multiple events' do
      let(:event_data) { [{ name: 'Bob', id: 123 }, { name: 'Alice', id: 456 }] }

      let(:first_event) { event_klass.new(data: event_data.first) }
      let(:second_event) { event_klass.new(data: event_data.last) }

      before do
        allow(worker_instance).to receive(:construct_event).with(event_klass, event_data.first).and_return(first_event)
        allow(worker_instance).to receive(:construct_event).with(event_klass, event_data.last).and_return(second_event)
      end

      it 'calls handle_event multiple times' do
        expect(worker_instance).to receive(:handle_event).once.with(first_event)
        expect(worker_instance).to receive(:handle_event).once.with(second_event)

        subject
      end

      it 'counts every handled event once' do
        allow(worker_instance).to receive(:handle_event)

        expect(Gitlab::EventStore::Metrics).to receive(:count_handled)
          .with(event_name: 'TestEvent', subscriber: worker, events_count: 2)

        subject
      end
    end

    context 'when using handle_event_in' do
      it 'schedules the event with correct parameters' do
        constructed_event = event_klass.new(data: event_data)

        expect(worker).to receive(:perform_in) do |delay, name, data|
          expect(delay).to eq(5.minutes)
          expect(name).to eq(event_name)
          expect(data).to eq(event_data.deep_stringify_keys)
          expect(data).to be_instance_of(Hash)
        end

        worker_instance.handle_event_in(5.minutes, constructed_event)
      end
    end
  end
end
