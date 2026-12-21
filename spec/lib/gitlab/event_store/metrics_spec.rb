# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::EventStore::Metrics, :prometheus, feature_category: :dap_event_platform do
  let(:event_class) { stub_const('TestEvent', Class.new(Gitlab::EventStore::Event)) }
  let(:subscriber) do
    stub_const('TestSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber

        urgency :high
      end
    end
  end

  let(:registry) { ::Prometheus::Client.registry }

  describe 'buckets' do
    it 'includes every LabKit duration bucket', :aggregate_failures do
      expect(described_class::PUBLISH_DURATION_BUCKETS).to include(*described_class::LABKIT_DURATION_BUCKETS)
      expect(described_class::DELIVERY_LAG_BUCKETS).to include(*described_class::LABKIT_DURATION_BUCKETS)
    end
  end

  describe '.observe_publish' do
    it 'counts the published events and observes the call duration', :aggregate_failures do
      described_class.observe_publish(event_class: event_class, events_count: 3, duration_s: 0.02)

      expect(registry.get(:gitlab_event_store_events_published_total).get(event: 'TestEvent')).to eq(3)
      expect(registry.get(:gitlab_event_store_publish_duration_seconds).get(event: 'TestEvent'))
        .to include(0.01 => 0, 0.025 => 1)
    end

    context 'when the emit_event_store_histogram_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_histogram_metrics: false)
      end

      it 'counts the published events without observing the call duration', :aggregate_failures do
        described_class.observe_publish(event_class: event_class, events_count: 3, duration_s: 0.02)

        expect(registry.get(:gitlab_event_store_events_published_total).get(event: 'TestEvent')).to eq(3)
        expect(registry.get(:gitlab_event_store_publish_duration_seconds)).to be_nil
      end
    end

    context 'when the emit_event_store_counter_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_counter_metrics: false)
      end

      it 'observes the call duration without counting the published events', :aggregate_failures do
        described_class.observe_publish(event_class: event_class, events_count: 3, duration_s: 0.02)

        expect(registry.get(:gitlab_event_store_events_published_total)).to be_nil
        expect(registry.get(:gitlab_event_store_publish_duration_seconds).get(event: 'TestEvent'))
          .to include(0.01 => 0, 0.025 => 1)
      end
    end
  end

  describe '.count_dispatch' do
    let(:labels) { { event: 'TestEvent', subscriber: 'TestSubscriber', urgency: 'high', status: 'enqueued' } }

    it 'counts the events by subscriber, urgency and status' do
      described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued',
        events_count: 2)

      expect(registry.get(:gitlab_event_store_dispatches_total).get(labels)).to eq(2)
    end

    it 'looks the counter up only once' do
      expect(Gitlab::Metrics).to receive(:counter).once.and_call_original

      2.times do
        described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued')
      end
    end

    it 'does not create a series for zero events' do
      described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued',
        events_count: 0)

      expect(registry.get(:gitlab_event_store_dispatches_total)).to be_nil
    end

    context 'when the emit_event_store_counter_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_counter_metrics: false)
      end

      it 'does not count the events' do
        described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued')

        expect(registry.get(:gitlab_event_store_dispatches_total)).to be_nil
      end
    end

    context 'when recording the metric raises' do
      let(:error) { StandardError.new('metrics file unavailable') }
      let(:counter) { instance_double(Prometheus::Client::Counter) }

      before do
        allow(Gitlab::Metrics).to receive(:counter).and_return(counter)
        allow(counter).to receive(:increment).and_raise(error)
      end

      it 'hands the error to Gitlab::ErrorTracking instead of raising it' do
        expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).with(error)

        expect do
          described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued')
        end.not_to raise_error
      end
    end
  end

  describe '.observe_delivery_lag' do
    it 'observes the lag once for every event the job carries' do
      described_class.observe_delivery_lag(event_name: 'TestEvent', subscriber: subscriber, lag_s: 0.2,
        events_count: 2)

      expect(registry.get(:gitlab_event_store_delivery_lag_seconds).get(event: 'TestEvent',
        subscriber: 'TestSubscriber', urgency: 'high')).to include(0.1 => 0, 0.5 => 2)
    end

    context 'when the emit_event_store_histogram_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_histogram_metrics: false)
      end

      it 'does not observe the lag' do
        described_class.observe_delivery_lag(event_name: 'TestEvent', subscriber: subscriber, lag_s: 0.2)

        expect(registry.get(:gitlab_event_store_delivery_lag_seconds)).to be_nil
      end
    end
  end

  describe '.count_handled' do
    let(:labels) { { event: 'TestEvent', subscriber: 'TestSubscriber', urgency: 'high' } }

    it 'counts the handled events by event, subscriber and urgency' do
      described_class.count_handled(event_name: 'TestEvent', subscriber: subscriber, events_count: 2)

      expect(registry.get(:gitlab_event_store_events_handled_total).get(labels)).to eq(2)
    end

    context 'when the subscriber sets no urgency' do
      let(:subscriber) do
        stub_const('TestSubscriber', Class.new).tap do |klass|
          klass.class_eval { include Gitlab::EventStore::Subscriber }
        end
      end

      it 'labels the events with the default low urgency' do
        described_class.count_handled(event_name: 'TestEvent', subscriber: subscriber, events_count: 1)

        expect(registry.get(:gitlab_event_store_events_handled_total).get(labels.merge(urgency: 'low'))).to eq(1)
      end
    end

    it 'does not create a series for zero events' do
      described_class.count_handled(event_name: 'TestEvent', subscriber: subscriber, events_count: 0)

      expect(registry.get(:gitlab_event_store_events_handled_total)).to be_nil
    end

    context 'when the emit_event_store_counter_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_counter_metrics: false)
      end

      it 'does not count the handled events' do
        described_class.count_handled(event_name: 'TestEvent', subscriber: subscriber, events_count: 2)

        expect(registry.get(:gitlab_event_store_events_handled_total)).to be_nil
      end
    end
  end

  describe '.count_dead_events' do
    let(:labels) { { event: 'TestEvent', subscriber: 'TestSubscriber', urgency: 'high' } }

    it 'counts the dead events by event, subscriber and urgency' do
      described_class.count_dead_events(event_name: 'TestEvent', subscriber: subscriber, events_count: 3)

      expect(registry.get(:gitlab_event_store_dead_events_total).get(labels)).to eq(3)
    end

    it 'does not create a series for zero events' do
      described_class.count_dead_events(event_name: 'TestEvent', subscriber: subscriber, events_count: 0)

      expect(registry.get(:gitlab_event_store_dead_events_total)).to be_nil
    end

    context 'when the emit_event_store_counter_metrics flag is disabled' do
      before do
        stub_feature_flags(emit_event_store_counter_metrics: false)
      end

      it 'does not count the dead events' do
        described_class.count_dead_events(event_name: 'TestEvent', subscriber: subscriber, events_count: 3)

        expect(registry.get(:gitlab_event_store_dead_events_total)).to be_nil
      end
    end
  end

  describe '.reset!' do
    it 'makes the next call look the metric up again' do
      described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued')
      described_class.reset!

      expect(Gitlab::Metrics).to receive(:counter).once.and_call_original

      described_class.count_dispatch(event_class: event_class, subscriber: subscriber, status: 'enqueued')
    end
  end
end
