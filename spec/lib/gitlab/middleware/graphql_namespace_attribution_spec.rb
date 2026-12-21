# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Middleware::GraphqlNamespaceAttribution, :request_store, feature_category: :api do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:app) { ->(env) { [200, {}, [env['rack.input'].read]] } }
  let(:middleware) { described_class.new(app) }
  let(:project_query) { { query: "{ project(fullPath: \"#{project.full_path}\") { id } }" } }

  before do
    stub_feature_flags(log_graphql_namespace_attribution: true)
  end

  def post_env(body, path: '/api/graphql', content_type: 'application/json', query_string: nil)
    path = "#{path}?#{query_string}" if query_string

    Rack::MockRequest.env_for(path, { method: 'POST', input: body, 'CONTENT_TYPE' => content_type }.compact)
  end

  def attribution
    ::Gitlab::Instrumentation::GraphqlNamespaceAttribution.payload[:graphql_namespace_attribution]
  end

  describe '#call' do
    it 'logs the root namespace a request names and what resolving it cost', :aggregate_failures do
      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(
        attributed: true, full_path_count: 1, token_count: 11, root_namespace_ids: [group.id], unresolved_count: 0
      )
      expect(attribution).not_to have_key(:reason)
      expect(attribution).to include(
        duration_s: be >= 0, parse_duration_s: be >= 0, lookup_duration_s: be >= 0, cpu_s: be >= 0,
        db_count: be > 0, db_duration_s: be >= 0, redis_calls: be >= 0, redis_duration_s: be >= 0
      )
    end

    it 'logs how long the parsing and the lookup took, and the CPU time of both' do
      allow(middleware).to receive(:monotonic_time).and_return(10.0, 10.25, 11.0)
      allow(::Gitlab::Metrics::System).to receive(:thread_cpu_time).and_return(1.0)
      allow(::Gitlab::Metrics::System).to receive(:thread_cpu_duration).with(1.0).and_return(0.125)

      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(duration_s: 1.0, parse_duration_s: 0.25, lookup_duration_s: 0.75, cpu_s: 0.125)
    end

    it 'leaves out the CPU time where the platform does not measure it', :aggregate_failures do
      allow(::Gitlab::Metrics::System).to receive(:thread_cpu_time).and_return(nil)

      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(attributed: true)
      expect(attribution).not_to have_key(:cpu_s)
    end

    it 'logs only its own database and Redis calls', :use_clean_rails_redis_caching, :aggregate_failures do
      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(
        db_count: be > 0, db_duration_s: be > 0, redis_calls: be > 0, redis_duration_s: be > 0
      )

      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(db_count: 0, db_duration_s: 0, redis_calls: 0, redis_duration_s: 0)
    end

    it 'checks the feature flag for the current request' do
      stub_feature_flags(log_graphql_namespace_attribution: ::Feature.current_request)

      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(attributed: true)
    end

    it 'runs after the rate limiters, so it does not see a request that they reject', :aggregate_failures do
      middlewares = Rails.application.middleware.middlewares

      expect(middlewares.index(described_class)).to be > middlewares.index(::Rack::Attack)
      expect(middlewares.index(described_class)).to be > middlewares.index(::Gitlab::Middleware::LabkitRackRateLimit)
    end

    it 'returns the response of the app, which reads the whole body' do
      body = project_query.to_json

      expect(middleware.call(post_env(body))).to eq([200, {}, [body]])
    end

    it 'attributes a GET request from its query string' do
      middleware.call(Rack::MockRequest.env_for("/api/graphql?#{project_query.to_query}"))

      expect(attribution).to include(attributed: true, root_namespace_ids: [group.id])
    end

    context 'when reading the params as Rails builds them for the controller' do
      it 'attributes what the query string names, which overrides the body' do
        middleware.call(post_env(project_query.to_json, query_string: { query: '{ currentUser { id } }' }.to_query))

        expect(attribution).to include(attributed: false, reason: 'unsupported_root_field')
      end

      it 'attributes a batch that an object body carries in _json next to a query' do
        middleware.call(post_env(project_query.merge(_json: [{ query: '{ currentUser { id } }' }]).to_json))

        expect(attribution).to include(attributed: false, reason: 'unsupported_root_field')
      end

      it 'attributes a POST without a body from its query string' do
        middleware.call(post_env('', content_type: nil, query_string: project_query.to_query))

        expect(attribution).to include(attributed: true, root_namespace_ids: [group.id])
      end

      it 'attributes a batch that an array body carries' do
        middleware.call(post_env([project_query, { query: '{ __typename }' }].to_json))

        expect(attribution).to include(attributed: true, root_namespace_ids: [group.id], token_count: 14)
      end

      it 'attributes a request that has no body stream from its query string' do
        env = post_env('', content_type: nil, query_string: project_query.to_query)
        env.delete('rack.input')

        described_class.new(->(_env) { [200, {}, []] }).call(env)

        expect(attribution).to include(attributed: true, root_namespace_ids: [group.id])
      end
    end

    it 'logs a root namespace once when several full paths are under it' do
      query = "{ project(fullPath: \"#{project.full_path}\") { id } group(fullPath: \"#{group.full_path}\") { id } }"

      middleware.call(post_env({ query: query }.to_json))

      expect(attribution).to include(full_path_count: 2, root_namespace_ids: [group.id])
    end

    context 'with the queries of a request' do
      let(:current_user_query) { { query: '{ currentUser { id } }' } }

      it 'attributes a query that names a project and the current user', :aggregate_failures do
        query = "{ project(fullPath: \"#{project.full_path}\") { id } currentUser { id } }"

        middleware.call(post_env({ query: query }.to_json))

        expect(attribution).to include(attributed: true, root_namespace_ids: [group.id], query_count: 1,
          queries: [include(root_namespace_ids: [group.id])])
        expect(attribution).not_to have_key(:reason)
      end

      it 'attributes a full path in any case to the query that names it', :aggregate_failures do
        query = "{ project(fullPath: \"#{project.full_path.upcase}\") { id } }"

        middleware.call(post_env({ query: query }.to_json))

        expect(attribution).to include(unresolved_count: 0, queries: [include(root_namespace_ids: [group.id])])
      end

      it 'logs what each query of a batch names', :aggregate_failures do
        unknown_query = { query: '{ group(fullPath: "no/such/group") { id } }' }

        middleware.call(post_env([project_query, current_user_query, unknown_query].to_json))

        expect(attribution).to include(attributed: true, root_namespace_ids: [group.id], unresolved_count: 1,
          query_count: 3)
        expect(attribution[:queries]).to match([
          include(root_namespace_ids: [group.id]), { reason: 'unsupported_root_field' }, { unresolved_count: 1 }
        ])
      end

      it 'logs the reason of each query of a batch that names no namespace', :aggregate_failures do
        middleware.call(post_env([current_user_query, { query: '{ __typename }' }].to_json))

        expect(attribution).to include(attributed: false, reason: 'unsupported_root_field', query_count: 2,
          queries: [{ reason: 'unsupported_root_field' }, { reason: 'no_namespace' }])
        expect(attribution).not_to have_key(:root_namespace_ids)
      end

      it 'logs only the first queries of a batch, and how many there are', :aggregate_failures do
        stub_const("#{described_class}::MAX_LOGGED_QUERIES", 1)

        middleware.call(post_env([project_query, current_user_query].to_json))

        expect(attribution).to include(query_count: 2, queries: [include(root_namespace_ids: [group.id])])
      end

      it 'logs no queries for a request it cannot read as queries', :aggregate_failures do
        middleware.call(post_env('{'))

        expect(attribution).not_to have_key(:query_count)
        expect(attribution).not_to have_key(:queries)
      end
    end

    it 'does not look up a full path that no route can match', :aggregate_failures do
      expect(::Gitlab::RateLimit::TargetNamespace).not_to receive(:id_for_full_path)

      middleware.call(post_env({ query: '{ project(fullPath: "a\\u0000b") { id } }' }.to_json))

      expect(attribution).to include(attributed: false, reason: 'invalid_full_path')
    end

    it 'attributes a request under the relative URL root' do
      stub_config_setting(relative_url_root: '/gitlab')

      middleware.call(post_env(project_query.to_json, path: '/gitlab/api/graphql'))

      expect(attribution).to include(attributed: true)
    end

    it 'counts a full path that names no namespace' do
      middleware.call(post_env({ query: '{ group(fullPath: "no/such/group") { id } }' }.to_json))

      expect(attribution).to include(attributed: true, root_namespace_ids: [], unresolved_count: 1)
    end

    it 'looks nothing up for a request it cannot attribute', :aggregate_failures do
      expect(::Gitlab::RateLimit::TargetNamespace).not_to receive(:id_for_full_path)

      middleware.call(post_env({ query: '{ currentUser { id } }' }.to_json))

      expect(attribution).to include(attributed: false, reason: 'unsupported_root_field', full_path_count: 0)
    end

    it 'reads the root namespace from the cache once it is cached', :use_clean_rails_redis_caching,
      unless: Gitlab.ee? do
      middleware.call(post_env(project_query.to_json))
      ::Gitlab::SafeRequestStore.clear!

      middleware.call(post_env(project_query.to_json))

      expect(attribution).to include(db_count: 0, redis_calls: 1, plans: [])
    end

    it 'does not attribute a query string that Rack cannot parse' do
      middleware.call(post_env(project_query.to_json, query_string: 'a=1&a[b]=2'))

      expect(attribution).to include(attributed: false, reason: 'invalid_params')
    end

    context 'with a body it does not parse' do
      it 'does not attribute a body that is not JSON, with or without a content type', :aggregate_failures do
        middleware.call(post_env('query=x', content_type: 'multipart/form-data; boundary=x'))

        expect(attribution).to include(attributed: false, reason: 'unsupported_content_type')

        ::Gitlab::SafeRequestStore.clear!
        middleware.call(post_env('query=x', content_type: nil, query_string: project_query.to_query))

        expect(attribution).to include(attributed: false, reason: 'unsupported_content_type')
      end

      it 'does not attribute a body that is not valid JSON' do
        middleware.call(post_env('{'))

        expect(attribution).to include(attributed: false, reason: 'invalid_json')
      end

      context 'with a body size limit' do
        let(:body) { project_query.to_json }

        before do
          stub_const("#{described_class}::MAX_BODY_BYTES", body.bytesize)
        end

        it 'attributes a body at the limit' do
          middleware.call(post_env(body))

          expect(attribution).to include(attributed: true)
        end

        it 'does not read a body over the limit', :aggregate_failures do
          env = post_env("#{body} ")

          expect(middleware.call(env)).to eq([200, {}, ["#{body} "]])
          expect(attribution).to include(attributed: false, reason: 'body_too_large')
        end

        it 'does not parse a body over the limit that has no content length' do
          env = post_env("#{body} ")
          env.delete('CONTENT_LENGTH')

          middleware.call(env)

          expect(attribution).to include(attributed: false, reason: 'body_too_large')
        end
      end
    end

    context 'with a request it does not measure' do
      it 'logs nothing for another path or method', :aggregate_failures do
        middleware.call(post_env(project_query.to_json, path: '/api/v4/projects'))
        middleware.call(Rack::MockRequest.env_for('/api/graphql', method: 'PUT', input: project_query.to_json))

        expect(attribution).to be_nil
      end

      it 'logs nothing when the feature flag is disabled' do
        stub_feature_flags(log_graphql_namespace_attribution: false)

        middleware.call(post_env(project_query.to_json))

        expect(attribution).to be_nil
      end
    end

    it 'tracks an error and still calls the app', :aggregate_failures do
      error = StandardError.new('boom')
      allow(::Gitlab::RateLimit::TargetNamespace).to receive(:id_for_full_path).and_raise(error)
      expect(::Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).with(error)

      expect(middleware.call(post_env(project_query.to_json)).first).to eq(200)
      expect(attribution).to be_nil
    end
  end
end
