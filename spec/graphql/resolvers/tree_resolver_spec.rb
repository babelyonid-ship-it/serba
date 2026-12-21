# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::TreeResolver, feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :repository) }
  let(:repository) { project.repository }

  specify do
    expect(described_class).to have_nullable_graphql_type(Types::Tree::TreeType)
  end

  describe '#resolve' do
    it 'resolves to a tree' do
      result = resolve_repository({ ref: "master" })

      expect(result).to be_an_instance_of(Tree)
    end

    it 'resolve to a recursive tree' do
      result = resolve_repository({ ref: "master", recursive: true })

      expect(result.trees[4].path).to eq('files/html')
    end

    context 'when repository does not exist' do
      it 'returns nil' do
        allow(repository).to receive(:exists?).and_return(false)

        result = resolve_repository({ ref: "master" })

        expect(result).to be_nil
      end
    end

    context 'with the repository read rate limit' do
      around do |example|
        Gitlab::IpAddressState.with('198.51.100.1') { example.run }
      end

      it 'rejects a throttled request before any Gitaly call', :aggregate_failures do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:repository_read_unauthenticated, scope: { ip: '198.51.100.1' })
          .and_return(true)
        expect(Gitlab::GitalyClient).not_to receive(:call)

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) do
          resolve_repository({ ref: "master" })
        end
      end

      it 'resolves when not throttled' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_return(false)

        expect(resolve_repository({ ref: "master" })).to be_an_instance_of(Tree)
      end
    end
  end

  def resolve_repository(args)
    resolve(described_class, obj: repository, args: args)
  end
end
