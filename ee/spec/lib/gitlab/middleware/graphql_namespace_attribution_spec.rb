# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Middleware::GraphqlNamespaceAttribution, :saas_gitlab_com_subscriptions, :request_store,
  feature_category: :api do
  let_it_be(:free_group) { create(:group) }
  let_it_be(:other_free_group) { create(:group) }
  let_it_be(:premium_group) { create(:group) }
  let_it_be(:subscription) { create(:gitlab_subscription, :premium, namespace: premium_group) }

  let(:app) { ->(_env) { [200, {}, []] } }
  let(:middleware) { described_class.new(app) }

  before do
    stub_feature_flags(log_graphql_namespace_attribution: true)
  end

  def call(groups = [free_group, premium_group])
    fields = groups.each_with_index.map { |group, index| "g#{index}: group(fullPath: \"#{group.full_path}\") { id }" }

    middleware.call(Rack::MockRequest.env_for('/api/graphql', method: 'POST',
      input: { query: "{ #{fields.join(' ')} }" }.to_json, 'CONTENT_TYPE' => 'application/json'))
  end

  def attribution
    ::Gitlab::Instrumentation::GraphqlNamespaceAttribution.payload[:graphql_namespace_attribution]
  end

  describe '#call' do
    it 'logs the plan of each root namespace' do
      call

      expect(attribution[:plans]).to match_array(%w[free premium])
    end

    it 'logs a plan once when several root namespaces have it' do
      call([free_group, other_free_group])

      expect(attribution).to include(root_namespace_ids: [free_group.id, other_free_group.id], plans: %w[free])
    end

    it 'logs the plan of each query of a batch' do
      queries = [free_group, premium_group, free_group].map do |group|
        { query: "{ group(fullPath: \"#{group.full_path}\") { id } }" }
      end

      middleware.call(Rack::MockRequest.env_for('/api/graphql', method: 'POST', input: queries.to_json,
        'CONTENT_TYPE' => 'application/json'))

      expect(attribution[:queries]).to eq([
        { root_namespace_ids: [free_group.id], plans: %w[free] },
        { root_namespace_ids: [premium_group.id], plans: %w[premium] },
        { root_namespace_ids: [free_group.id], plans: %w[free] }
      ])
    end

    it 'reads each root namespace and its plan from the cache once they are cached', :use_clean_rails_redis_caching do
      call
      ::Gitlab::SafeRequestStore.clear!

      call

      expect(attribution).to include(db_count: 0, redis_calls: 4)
    end
  end
end
