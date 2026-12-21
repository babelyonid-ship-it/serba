# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::SidekiqMiddleware::EventStoreMetrics, :freeze_time, feature_category: :dap_event_platform do
  let(:subscriber) do
    stub_const('EventSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber

        def handle_event(event); end
      end
    end
  end

  let(:worker) { subscriber.new }
  let(:data) { { 'id' => 1 } }
  let(:job) { { 'args' => ['TestEvent', data], 'created_at' => 3.seconds.ago.to_f } }

  subject(:call) { described_class.new.call(worker, job, 'default') { nil } }

  it 'yields to the rest of the chain' do
    expect { |b| described_class.new.call(worker, job, 'default', &b) }.to yield_control
  end

  it 'observes the seconds since the event was published' do
    expect(Gitlab::EventStore::Metrics).to receive(:observe_delivery_lag)
      .with(event_name: 'TestEvent', subscriber: subscriber, lag_s: 3.0, events_count: 1)

    call
  end

  context 'when the job carries a group of events' do
    let(:data) { [{ 'id' => 1 }, { 'id' => 2 }] }

    it 'observes the lag for each event' do
      expect(Gitlab::EventStore::Metrics).to receive(:observe_delivery_lag)
        .with(event_name: 'TestEvent', subscriber: subscriber, lag_s: 3.0, events_count: 2)

      call
    end
  end

  context 'when the concurrency limiter resumed the job' do
    let(:job) do
      super().merge('enqueued_at' => 3.seconds.ago.to_f, 'concurrency_limit_buffered_at' => 10.seconds.ago.to_f)
    end

    it 'adds the time the job spent buffered' do
      expect(Gitlab::EventStore::Metrics).to receive(:observe_delivery_lag)
        .with(event_name: 'TestEvent', subscriber: subscriber, lag_s: 10.0, events_count: 1)

      call
    end
  end

  context 'when the publishing host clock is ahead' do
    let(:job) { { 'args' => ['TestEvent', data], 'created_at' => 3.seconds.from_now.to_f } }

    it 'observes zero lag' do
      expect(Gitlab::EventStore::Metrics).to receive(:observe_delivery_lag)
        .with(event_name: 'TestEvent', subscriber: subscriber, lag_s: 0, events_count: 1)

      call
    end
  end

  shared_examples 'does not observe the lag' do
    it 'does not observe the lag' do
      expect(Gitlab::EventStore::Metrics).not_to receive(:observe_delivery_lag)

      call
    end
  end

  context 'when the job is a retry' do
    let(:job) { super().merge('retry_count' => 0) }

    it_behaves_like 'does not observe the lag'
  end

  context 'when the job was interrupted' do
    let(:job) { super().merge('interrupted_count' => 1) }

    it_behaves_like 'does not observe the lag'
  end

  context 'when the job has no created_at' do
    let(:job) { { 'args' => ['TestEvent', data] } }

    it_behaves_like 'does not observe the lag'
  end

  context 'when the worker is not an EventStore subscriber' do
    let(:worker) do
      Class.new do
        def self.name
          'OtherWorker'
        end

        include ApplicationWorker
      end.new
    end

    it_behaves_like 'does not observe the lag'
  end
end
