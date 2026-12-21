# frozen_string_literal: true

module Resolvers
  module Snippets
    class BlobsResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource
      include LooksAhead

      TOTAL_BLOB_DATA_SIZE_LIMIT = 20.megabytes
      HUMAN_LIMIT = ActiveSupport::NumberHelper.number_to_human_size(TOTAL_BLOB_DATA_SIZE_LIMIT)
      SIZE_LIMIT_EXCEEDED_ERROR = "Max blobs size limit exceeded (%{total} / #{HUMAN_LIMIT}).".freeze

      DATA_FIELDS = %i[rich_data plain_data raw_plain_data].freeze
      # Bytes read per blob for metadata-only queries; must stay above the 200 byte LFS pointer
      # size. `binary` is scanned from whatever bytes were loaded, so a blob whose first binary
      # byte falls past this prefix can report differently than a data-field query on it.
      METADATA_BLOB_SIZE_LIMIT = 8_000

      type Types::Snippets::BlobType.connection_type, null: true
      authorize :read_snippet
      calls_gitaly!
      authorizes_object!

      alias_method :snippet, :object

      argument :paths, [GraphQL::Types::String],
        required: false,
        description: 'Paths of the blobs.'

      private

      def resolve_with_lookahead(paths: [])
        if snippet.empty_repo?
          blob = snippet.blob
          # The content is already loaded with the snippet row, so only data fields cost anything.
          accumulate_blob_data_size!(capped_size(blob.size)) if data_fields_selected?

          return [blob]
        end

        all_files = snippet_files
        paths = all_files if paths.empty?

        # Only ask Gitaly for paths the snippet has, so the work per field is bounded by
        # Snippet::MAX_FILE_COUNT however many paths the client sends. Requested paths that
        # don't exist can't resolve anyway and are still counted below.
        blobs = fetch_blobs(paths & all_files)

        # Flag snippets that may hide files: fewer blobs than requested paths (e.g. non-utf8
        # filenames the snippet can't resolve), or distinct raw-byte filenames that normalize
        # to the same UTF-8 string via EncodingHelper.encode!.
        context[:unretrievable_blobs?] = blobs.size < paths.size || paths.size != paths.uniq.size

        blobs
      end

      # @note Aliased `blobs` fields on one snippet each get their own resolver, so share the
      #   listing through the query context instead of one ListFiles RPC per alias.
      def snippet_files
        files_by_snippet = context[:snippet_all_files] ||= {}
        files_by_snippet[snippet.id] ||= snippet.all_files
      end

      def fetch_blobs(paths)
        # `Snippet#blobs` treats an empty list as "all files", which is not what a request
        # for paths outside the snippet means.
        return [] if paths.empty?

        if data_fields_selected?
          validate_blob_data_size_within_limit!(paths)

          snippet.blobs(paths)
        else
          # Not charged against the budget; metadata-only queries never read blob content.
          # The prefix size above, together with the file count bound, limits how much a
          # request can pull instead.
          snippet.blobs(paths, blob_size_limit: METADATA_BLOB_SIZE_LIMIT)
        end
      end

      # @note Check both connection shapes: `LooksAhead#node_selection` only returns one of them.
      def data_fields_selected?
        node_selections = [lookahead.selection(:nodes), lookahead.selection(:edges).selection(:node)]

        node_selections.any? { |node| DATA_FIELDS.any? { |field| node.selects?(field) } }
      end

      def validate_blob_data_size_within_limit!(paths)
        items = paths.map { |path| [snippet.default_branch, path] }
        # blob_size_limit: 0 returns blob metadata (including the true size) without
        # loading any content, so the check itself stays cheap.
        # `snippet.blobs` will truncate blobs larger than MAX_DATA_DISPLAY_SIZE by default
        batch_size = snippet.repository.blobs_at(items, blob_size_limit: 0).sum do |blob|
          capped_size(blob.size)
        end

        accumulate_blob_data_size!(batch_size)
      end

      def capped_size(size)
        [size, Gitlab::Git::Blob::MAX_DATA_DISPLAY_SIZE].min
      end

      # @note `blobs` can be aliased many times in one query, each alias getting its own resolver, so
      #   the running total lives on the query context. Only count fields that pass the check: one
      #   that raises never reads blob data, so counting it would block later fields that fit.
      def accumulate_blob_data_size!(bytes)
        running_total = context[:snippet_blob_data_bytes].to_i + bytes

        if running_total > TOTAL_BLOB_DATA_SIZE_LIMIT
          total = ActiveSupport::NumberHelper.number_to_human_size(running_total)
          raise Gitlab::Graphql::Errors::ArgumentError, format(SIZE_LIMIT_EXCEEDED_ERROR, total: total)
        end

        context[:snippet_blob_data_bytes] = running_total
      end
    end
  end
end

Resolvers::Snippets::BlobsResolver.prepend_mod
