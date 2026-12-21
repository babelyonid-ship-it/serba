# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Subscriptions::DroppedEvents, feature_category: :api do
  describe '.count' do
    let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

    before do
      allow(described_class).to receive(:counter).and_return(counter)
    end

    it 'counts the events under the snake_case subscription name' do
      described_class.count('namespaceWorkItemChanges', :rate_limited, 2)

      expect(counter).to have_received(:increment)
        .with({ subscription: 'namespace_work_item_changes', reason: 'rate_limited' }, 2)
    end
  end

  describe '.log_rate_limited' do
    let(:project) { build_stubbed(:project) }

    before do
      allow(Gitlab::AppJsonLogger).to receive(:info)
    end

    it 'logs the scope that the event was counted against' do
      described_class.log_rate_limited(::Subscriptions::Ci::Pipelines::StatusesUpdated,
        :ci_pipeline_statuses_subscription, { project: project })

      expect(Gitlab::AppJsonLogger).to have_received(:info).with(
        Labkit::Fields::LOG_MESSAGE => 'GraphQL subscription event dropped by rate limit',
        Labkit::Fields::CLASS_NAME => described_class.name,
        'subscription' => 'statusesUpdated',
        'rate_limit_key' => 'ci_pipeline_statuses_subscription',
        Labkit::Fields::GL_PROJECT_ID => project.id
      )
    end

    it 'logs a scope given as a model ID as an integer' do
      described_class.log_rate_limited(::Subscriptions::WorkItems::NamespaceWorkItemChanges,
        :namespace_work_item_changes_broadcast, { namespace: '42' })

      expect(Gitlab::AppJsonLogger).to have_received(:info)
        .with(hash_including(Labkit::Fields::GL_NAMESPACE_ID => 42))
    end

    it 'logs no ID for a scope without a standard field or without a value' do
      described_class.log_rate_limited(::Subscriptions::WorkItems::SavedViewUpdated,
        :work_item_saved_view_broadcast, { saved_view: '7', project: nil })

      expect(Gitlab::AppJsonLogger).to have_received(:info).with(
        Labkit::Fields::LOG_MESSAGE => 'GraphQL subscription event dropped by rate limit',
        Labkit::Fields::CLASS_NAME => described_class.name,
        'subscription' => 'savedViewUpdated',
        'rate_limit_key' => 'work_item_saved_view_broadcast'
      )
    end

    context 'when the log_graphql_subscription_dropped_events flag is disabled' do
      before do
        stub_feature_flags(log_graphql_subscription_dropped_events: false)
      end

      it 'logs nothing' do
        described_class.log_rate_limited(::Subscriptions::Ci::Pipelines::StatusesUpdated,
          :ci_pipeline_statuses_subscription, { project: project })

        expect(Gitlab::AppJsonLogger).not_to have_received(:info)
      end
    end
  end
end
