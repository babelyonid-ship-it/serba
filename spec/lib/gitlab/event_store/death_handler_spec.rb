# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::EventStore::DeathHandler, feature_category: :dap_event_platform do
  let(:event_class) { stub_const('TestEvent', Class.new(Gitlab::EventStore::Event)) }
  let(:subscriber) do
    stub_const('TestSubscriber', Class.new).tap do |klass|
      klass.class_eval do
        include Gitlab::EventStore::Subscriber

        def handle_event(event); end
      end
    end
  end

  let(:data) { { 'id' => 1 } }
  let(:job) { { 'class' => subscriber.name, 'args' => [event_class.name, data] } }

  subject(:handle_death) { described_class.handler(job, StandardError.new('last attempt failed')) }

  it 'counts the dead event for the subscriber' do
    expect(Gitlab::EventStore::Metrics).to receive(:count_dead_events)
      .with(event_name: 'TestEvent', subscriber: subscriber, events_count: 1)

    handle_death
  end

  context 'when the job carries a group of events' do
    let(:data) { [{ 'id' => 1 }, { 'id' => 2 }] }

    it 'counts every event in the job' do
      expect(Gitlab::EventStore::Metrics).to receive(:count_dead_events)
        .with(event_name: 'TestEvent', subscriber: subscriber, events_count: 2)

      handle_death
    end
  end

  shared_examples 'does not count dead events' do
    it 'does not count dead events' do
      expect(Gitlab::EventStore::Metrics).not_to receive(:count_dead_events)

      handle_death
    end
  end

  context 'when the job is not for an EventStore subscriber' do
    let(:job) { { 'class' => 'Gitlab::EventStore::Store', 'args' => [event_class.name, data] } }

    it_behaves_like 'does not count dead events'
  end

  context 'when the worker class no longer exists' do
    let(:job) { { 'class' => 'RemovedSubscriberWorker', 'args' => [event_class.name, data] } }

    it_behaves_like 'does not count dead events'
  end

  context 'when the job arguments are compressed' do
    let(:data) { [{ 'id' => 1 }, { 'id' => 2 }] }
    let(:job) do
      { 'class' => subscriber.name }.tap do |job|
        Gitlab::SidekiqMiddleware::SizeLimiter::Compressor.compress(job, Sidekiq.dump_json([event_class.name, data]))
      end
    end

    it 'counts every event in the decompressed job without changing the job', :aggregate_failures do
      expect(Gitlab::EventStore::Metrics).to receive(:count_dead_events)
        .with(event_name: 'TestEvent', subscriber: subscriber, events_count: 2)

      expect { handle_death }.not_to change { job }
    end
  end

  context 'when the first argument is not an event class' do
    let(:job) { { 'class' => subscriber.name, 'args' => ['NotAnEvent', data] } }

    it_behaves_like 'does not count dead events'
  end
end
