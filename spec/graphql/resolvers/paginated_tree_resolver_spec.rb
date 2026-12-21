# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::PaginatedTreeResolver, feature_category: :source_code_management do
  include GraphqlHelpers

  # `freeze: false` is required: some `let_it_be` subjects can't be frozen by default.
  # Don't drop these opt-outs or use `let_it_be_with_reload`/`refind`
  # (see gitlab-org/gitlab#602925).
  let_it_be(:project, freeze: false) { create(:project, :repository) }
  let_it_be(:repository, freeze: false) { project.repository }

  specify do
    expect(described_class).to have_nullable_graphql_type(Types::Tree::TreeType.connection_type)
  end

  describe '#resolve', :aggregate_failures do
    subject(:resolved_tree) { resolve_repository(args, opts) }

    let(:args) { { ref: 'master' } }
    let(:opts) { {} }

    let(:start_cursor) { subject.start_cursor }
    let(:end_cursor) { subject.end_cursor }
    let(:items) { subject.items }
    let(:entries) { items.first.entries }

    it 'resolves to a collection with a tree object' do
      expect(items.first).to be_an_instance_of(Tree)

      expect(start_cursor).to be_nil
      expect(end_cursor).to be_blank
      expect(entries.count).to eq(repository.tree.entries.count)
    end

    context 'with recursive option' do
      let(:args) { super().merge(recursive: true) }

      it 'resolve to a recursive tree' do
        expect(entries[4].path).to eq('files/html')
      end
    end

    context 'with limited max_page_size' do
      let(:opts) { { max_page_size: 5 } }

      it 'resolves to a pagination collection with a tree object' do
        expect(items.first).to be_an_instance_of(Tree)

        expect(start_cursor).to be_nil
        expect(end_cursor).to be_present
        expect(entries.count).to eq(5)
      end
    end

    context 'when repository does not exist' do
      before do
        allow(repository).to receive(:exists?).and_return(false)
      end

      it 'returns nil' do
        is_expected.to be_nil
      end
    end

    context 'when repository is empty' do
      before do
        allow(repository).to receive(:empty?).and_return(true)
      end

      it 'returns nil' do
        is_expected.to be_nil
      end
    end

    describe 'Cursor pagination' do
      context 'when cursor is invalid' do
        let(:args) { super().merge(after: 'invalid') }

        it 'generates an error' do
          expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::BaseError) { resolved_tree }
          expect(resolved_tree.extensions.keys).to match_array([:code, :gitaly_code, :service])
        end
      end

      context 'when the page token is stale' do
        before do
          grpc_err = GRPC::InvalidArgument.new('could not find starting OID: invalid')
          allow(repository).to receive(:tree).and_raise(Gitlab::Git::InvalidPageToken, grpc_err)
        end

        it 'generates an error carrying the gRPC details' do
          expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::BaseError) { resolved_tree }
          expect(resolved_tree.extensions).to eq(code: 'invalid_argument', gitaly_code: 3, service: 'git')
        end
      end

      it 'returns all tree entries during cursor pagination' do
        cursor = nil

        expected_entries = repository.tree.entries.map(&:path)
        collected_entries = []

        loop do
          result = resolve_repository(args.merge(after: cursor), max_page_size: 10)

          collected_entries += result.items.first.entries.map(&:path)

          expect(result.start_cursor).to eq(cursor)
          cursor = result.end_cursor

          break if cursor.blank?
        end

        expect(collected_entries).to match_array(expected_entries)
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

        expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::ResourceNotAvailable) { resolved_tree }
      end

      it 'resolves when not throttled' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_return(false)

        expect(items.first).to be_an_instance_of(Tree)
      end
    end

    describe 'Custom error handling' do
      before do
        grpc_err = GRPC::Unavailable.new
        allow(repository).to receive(:tree).and_raise(Gitlab::Git::CommandError, grpc_err)
      end

      context 'when gitaly is not available' do
        it 'generates an unavailable error' do
          expect_graphql_error_to_be_created(Gitlab::Graphql::Errors::BaseError) { resolved_tree }
          expect(resolved_tree.extensions).to eq(code: 'unavailable', gitaly_code: 14, service: 'git')
        end
      end
    end
  end

  def resolve_repository(args, opts = {})
    field_options = {
      name: 'field_value',
      owner: resolver_parent,
      resolver_class: described_class,
      connection_extension: Gitlab::Graphql::Extensions::ExternallyPaginatedArrayExtension
    }.merge(opts)

    field = ::Types::BaseField.new(**field_options)
    resolve_field(field, repository, args: args, object_type: resolver_parent)
  end
end
