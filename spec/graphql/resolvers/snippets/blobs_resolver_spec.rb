# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Snippets::BlobsResolver, feature_category: :source_code_management do
  include GraphqlHelpers

  specify do
    expect(described_class).to have_nullable_graphql_type(Types::Snippets::BlobType.connection_type)
  end

  describe '#resolve' do
    let_it_be(:current_user) { create(:user) }
    let_it_be(:snippet) { create(:personal_snippet, :private, :repository, author: current_user) }

    let(:query_context) { {} }
    # Select the data fields by default so the size limit applies.
    let(:lookahead) { positive_lookahead }

    context 'when user is not authorized' do
      let(:other_user) { create(:user) }

      it 'redacts the field' do
        expect(resolve_blobs(snippet, user: other_user)).to be_nil
        expect(query_context[:unretrievable_blobs?]).to be(false)
      end
    end

    context 'when using no filter' do
      it 'returns all snippet blobs' do
        result = resolve_blobs(snippet, args: {})

        expect(result).to match_array(snippet.list_files.map do |file|
          have_attributes(path: file)
        end)
        expect(query_context[:unretrievable_blobs?]).to be(false)
      end
    end

    context 'when using filters' do
      context 'when paths is a single string' do
        it 'returns an array of files' do
          path = 'CHANGELOG'

          expect(resolve_blobs(snippet, paths: [path])).to contain_exactly(have_attributes(path: path))
          expect(query_context[:unretrievable_blobs?]).to be(false)
        end
      end

      context 'when the argument does not match anything' do
        it 'returns an empty result without fetching blobs', :aggregate_failures do
          expect(snippet.repository).not_to receive(:blobs_at)

          expect(resolve_blobs(snippet, paths: ['does not exist'])).to be_empty
          expect(query_context[:unretrievable_blobs?]).to be(true)
        end
      end

      context 'when most requested paths are not in the snippet' do
        let(:paths) { Array.new(500) { |i| "missing-#{i}" } << 'CHANGELOG' }

        # Bounds Gitaly work by the snippet's file count rather than by the request size, so
        # the resolver needs no complexity scaling on `paths`.
        it 'only fetches the paths the snippet has and flags the rest', :aggregate_failures do
          expect(snippet.repository).to receive(:blobs_at)
            .with([[snippet.default_branch, 'CHANGELOG']], blob_size_limit: anything)
            .twice.and_call_original

          expect(resolve_blobs(snippet, paths: paths)).to contain_exactly(have_attributes(path: 'CHANGELOG'))
          expect(query_context[:unretrievable_blobs?]).to be(true)
        end
      end

      context 'when the same snippet is resolved more than once in a query' do
        it 'lists the snippet files once' do
          expect(snippet).to receive(:all_files).once.and_call_original

          resolve_blobs(snippet, paths: %w[CHANGELOG])
          resolve_blobs(snippet, paths: %w[README.md])
        end
      end

      context 'when paths contains duplicates' do
        it 'returns each blob once and flags the request', :aggregate_failures do
          expect(snippet.repository).to receive(:blobs_at)
            .with([[snippet.default_branch, 'CHANGELOG']], blob_size_limit: anything)
            .twice.and_call_original

          expect(resolve_blobs(snippet, paths: %w[CHANGELOG CHANGELOG]))
            .to contain_exactly(have_attributes(path: 'CHANGELOG'))
          expect(query_context[:unretrievable_blobs?]).to be(true)
        end
      end

      context 'when paths is an array of string' do
        it 'returns an array of files' do
          paths = ['CHANGELOG', 'README.md']

          expect(resolve_blobs(snippet, paths: paths)).to match_array(paths.map do |file|
            have_attributes(path: file)
          end)
          expect(query_context[:unretrievable_blobs?]).to be(false)
        end
      end
    end

    context 'when snippet has ambiguous files from encoding collision #security' do
      let(:fake_blobs) { [instance_double(Gitlab::Git::Blob), instance_double(Gitlab::Git::Blob)] }

      before do
        allow(snippet).to receive_messages(all_files: %w[€xecute.sh €xecute.sh], blobs: fake_blobs)
      end

      it 'flags unretrievable blobs even when all blobs are returned' do
        resolve_blobs(snippet, args: {})

        expect(query_context[:unretrievable_blobs?]).to be(true)
      end
    end

    context 'when the total blob data size exceeds the limit' do
      let(:paths) { %w[CHANGELOG README.md LICENSE] }
      let(:blob_size) { 8.megabytes }
      let(:blobs) { snippet.blobs(paths) }

      before do
        allow(snippet.repository).to receive(:blobs_at).and_return(blobs)
        blobs.each { |blob| allow(blob).to receive(:size).and_return(blob_size) }
      end

      it 'creates an argument error' do
        expect_graphql_error_to_be_created(
          Gitlab::Graphql::Errors::ArgumentError, /Max blobs size limit exceeded/
        ) do
          resolve_blobs(snippet, paths: paths)
        end
      end

      context 'when no data field is selected' do
        let(:lookahead) { negative_lookahead }

        it 'loads a short prefix of each blob and does not charge the request total', :aggregate_failures do
          expect(snippet.repository).to receive(:blobs_at)
            .with(anything, blob_size_limit: described_class::METADATA_BLOB_SIZE_LIMIT)
            .once.and_return(blobs)

          expect(resolve_blobs(snippet, paths: paths).to_a).to all(be_a(Blob))
          expect(query_context[:snippet_blob_data_bytes]).to be_nil
        end
      end
    end

    context 'when no data field is selected and the blob exceeds the prefix' do
      let(:lookahead) { negative_lookahead }
      let(:path) { 'files/markdown/ruby-style-guide.md' }

      # Pinned as a literal: the prefix has to stay long enough to classify a blob as binary and
      # to hold an LFS pointer, so shrinking it must be a deliberate edit here.
      it 'loads only the prefix and still reports the full size', :aggregate_failures do
        blob = resolve_blobs(snippet, paths: [path]).to_a.first

        expect(blob.loaded_size).to eq(8_000)
        expect(blob.size).to be > 8_000
        expect(blob).to be_truncated
      end
    end

    context 'when a blob is larger than the data display limit' do
      let(:paths) { %w[CHANGELOG README.md] }
      let(:blobs) { snippet.blobs(paths) }

      before do
        allow(snippet.repository).to receive(:blobs_at).and_return(blobs)
        blobs.each do |blob|
          allow(blob).to receive(:size).and_return(described_class::TOTAL_BLOB_DATA_SIZE_LIMIT)
        end
      end

      it 'charges the limit for the truncated data rather than the full file size', :aggregate_failures do
        expect(resolve_blobs(snippet, paths: paths).to_a).to all(be_a(Blob))

        expect(query_context[:snippet_blob_data_bytes])
          .to eq(paths.size * Gitlab::Git::Blob::MAX_DATA_DISPLAY_SIZE)
      end
    end

    context 'when each blobs field stays under the limit' do
      let(:paths) { %w[CHANGELOG README.md] }
      let(:blobs) { snippet.blobs(paths) }
      let(:blob_size) { 6.megabytes }

      before do
        # Resolve the blobs before stubbing: `snippet.blobs` calls `blobs_at` itself, so a
        # stub block that referenced the `blobs` let lazily would recurse into the stub.
        all_blobs = blobs

        allow(snippet.repository).to receive(:blobs_at) { |items, **| all_blobs.take(items.size) }
        all_blobs.each { |blob| allow(blob).to receive(:size).and_return(blob_size) }
      end

      it 'does not charge a refused field, so a later field that fits still resolves', :aggregate_failures do
        expect(resolve_blobs(snippet, paths: paths).to_a).to all(be_a(Blob))
        expect(query_context[:snippet_blob_data_bytes]).to eq(12.megabytes)

        expect_graphql_error_to_be_created(
          Gitlab::Graphql::Errors::ArgumentError, /Max blobs size limit exceeded/
        ) do
          resolve_blobs(snippet, paths: paths)
        end

        expect(query_context[:snippet_blob_data_bytes]).to eq(12.megabytes)

        expect(resolve_blobs(snippet, paths: %w[CHANGELOG]).to_a).to all(be_a(Blob))
        expect(query_context[:snippet_blob_data_bytes]).to eq(18.megabytes)
      end

      it 'creates an argument error once the request total exceeds the limit', :aggregate_failures do
        expect(resolve_blobs(snippet, paths: paths).to_a).to all(be_a(Blob))

        expect_graphql_error_to_be_created(
          Gitlab::Graphql::Errors::ArgumentError, /Max blobs size limit exceeded/
        ) do
          resolve_blobs(snippet, paths: paths)
        end
      end
    end

    context 'when the snippet has no repository' do
      let_it_be(:db_snippet) { create(:personal_snippet, :private, author: current_user) }

      it 'counts the database-backed blob toward the request total', :aggregate_failures do
        expect(resolve_blobs(db_snippet, args: {}).to_a).to all(be_a(Blob))

        expect(query_context[:snippet_blob_data_bytes]).to eq(db_snippet.content.bytesize)
      end

      context 'when no data field is selected' do
        let(:lookahead) { negative_lookahead }

        it 'does not charge the request total', :aggregate_failures do
          expect(resolve_blobs(db_snippet, args: {}).to_a).to all(be_a(Blob))

          expect(query_context[:snippet_blob_data_bytes]).to be_nil
        end
      end

      context 'when the content is larger than the data display limit' do
        before do
          allow(db_snippet.blob).to receive(:size).and_return(described_class::TOTAL_BLOB_DATA_SIZE_LIMIT)
        end

        it 'charges the limit for the truncated data rather than the full content', :aggregate_failures do
          expect(resolve_blobs(db_snippet, args: {}).to_a).to all(be_a(Blob))

          expect(query_context[:snippet_blob_data_bytes])
            .to eq(Gitlab::Git::Blob::MAX_DATA_DISPLAY_SIZE)
        end

        it 'creates an argument error once the request total exceeds the limit', :aggregate_failures do
          # Each field is charged the 10MB display cap, so the third one crosses the 20MB total.
          2.times { expect(resolve_blobs(db_snippet, args: {}).to_a).to all(be_a(Blob)) }

          expect_graphql_error_to_be_created(
            Gitlab::Graphql::Errors::ArgumentError, /Max blobs size limit exceeded/
          ) do
            resolve_blobs(db_snippet, args: {})
          end
        end
      end
    end
  end

  def resolve_blobs(snippet, user: current_user, paths: [], args: { paths: paths }, has_unretrievable_blobs: false)
    query_context[:current_user] = user
    query_context[:unretrievable_blobs?] = has_unretrievable_blobs
    resolve(described_class, args: args, ctx: query_context, obj: snippet, lookahead: lookahead)
  end
end
