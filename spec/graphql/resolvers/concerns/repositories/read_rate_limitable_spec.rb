# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Repositories::ReadRateLimitable, :clean_gitlab_redis_rate_limiting,
  feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:root_namespace) { project.root_ancestor }

  let(:request) { ActionDispatch::TestRequest.create }

  let(:resolver_class) do
    Class.new(Resolvers::BaseResolver) do
      include ::Repositories::ReadRateLimitable

      type GraphQL::Types::Boolean, null: true

      def resolve(**_args)
        check_repository_read_rate_limit!(object)

        true
      end
    end
  end

  subject(:resolve_check) do
    resolve(resolver_class, obj: project, ctx: { current_user: current_user, request: request })
  end

  shared_examples 'skips the per-IP key and checks the namespace key' do
    it 'never keys on a blank IP and still applies the namespace key', :aggregate_failures do
      expect(Gitlab::ApplicationRateLimiter).not_to receive(:throttled?)
        .with(:repository_read_unauthenticated, anything)
      expect(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
        .with(:repository_read_unauthenticated_namespace, scope: { namespace: root_namespace })
        .and_return(false)

      expect(resolve_check).to be(true)
    end
  end

  context 'when authenticated' do
    let(:current_user) { user }

    it 'checks the per-user key against the request', :aggregate_failures do
      expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, user, :repository_read, scope: { user: user })
        .and_return(false)

      expect(resolve_check).to be(true)
    end

    it 'raises when the per-user key is throttled' do
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, user, :repository_read, scope: { user: user })
        .and_return(true)

      expect_graphql_error_to_be_created(
        Gitlab::Graphql::Errors::ResourceNotAvailable,
        Gitlab::ApplicationRateLimiter.throttled_error_message
      ) { resolve_check }
    end

    context 'when the context has no request' do
      let(:request) { nil }

      it 'falls back to throttled? without a request' do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read, scope: { user: user })
          .and_return(false)

        expect(resolve_check).to be(true)
      end
    end
  end

  context 'when anonymous' do
    let(:current_user) { nil }

    it 'checks the per-IP key, then the per-namespace key', :aggregate_failures do
      expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated, scope: { ip: request.ip })
        .and_return(false)
      expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated_namespace, scope: { namespace: root_namespace })
        .and_return(false)

      expect(resolve_check).to be(true)
    end

    it 'raises on the per-IP key and does not check the namespace key', :aggregate_failures do
      expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated, scope: { ip: request.ip })
        .and_return(true)
      expect(Gitlab::ApplicationRateLimiter).not_to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated_namespace, anything)

      expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_check }
    end

    it 'raises on the per-namespace key' do
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated, scope: { ip: request.ip })
        .and_return(false)
      allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
        .with(request, nil, :repository_read_unauthenticated_namespace, scope: { namespace: root_namespace })
        .and_return(true)

      expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_check }
    end

    context 'when no IP address is available' do
      let(:request) { nil }

      around do |example|
        Gitlab::IpAddressState.with(nil) { example.run }
      end

      it_behaves_like 'skips the per-IP key and checks the namespace key'
    end

    context 'when the IP address is blank' do
      let(:request) { nil }

      around do |example|
        Gitlab::IpAddressState.with('') { example.run }
      end

      it_behaves_like 'skips the per-IP key and checks the namespace key'
    end

    context 'when the ActionCable worker has set an IP address' do
      let(:request) { nil }

      around do |example|
        Gitlab::IpAddressState.with('198.51.100.1') { example.run }
      end

      it 'keys the per-IP check against the stored IP' do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read_unauthenticated, scope: { ip: '198.51.100.1' })
          .and_return(false)
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read_unauthenticated_namespace, scope: { namespace: root_namespace })
          .and_return(false)

        expect(resolve_check).to be(true)
      end
    end
  end

  describe 'end-to-end behavior' do
    let_it_be(:other_user) { create(:user) }
    let_it_be(:other_project) { create(:project) }

    def resolve_as(actor, obj: project)
      resolve(resolver_class, obj: obj, ctx: { current_user: actor, request: request })
    end

    context 'when authenticated' do
      before do
        stub_application_setting(repository_read_request_limit: 1)
        stub_feature_flags(enforce_repository_read_rate_limit: user)
      end

      it 'raises for the user the flag is enabled for', :aggregate_failures do
        expect(resolve_as(user)).to be(true)

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_as(user) }
      end

      it 'does not raise for a user the flag is not enabled for' do
        expect(Array.new(3) { resolve_as(other_user) }).to all(be(true))
      end
    end

    context 'when anonymous' do
      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
        stub_feature_flags(enforce_repository_read_rate_limit: root_namespace)
      end

      it 'raises for the namespace the flag is enabled for', :aggregate_failures do
        expect(resolve_as(nil)).to be(true)

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolve_as(nil) }
      end

      it 'does not raise for a namespace the flag is not enabled for' do
        expect(Array.new(3) { resolve_as(nil, obj: other_project) }).to all(be(true))
      end
    end
  end
end
