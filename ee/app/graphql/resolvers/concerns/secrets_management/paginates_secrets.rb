# frozen_string_literal: true

# OpenBao lists secrets in key order and only pages forward (`after` = last key
# seen), so the cursor is the secret name.
module SecretsManagement
  module PaginatesSecrets
    extend ActiveSupport::Concern

    # The inherited cursor is the item index, which OpenBao can't page from.
    class Connection < ::Gitlab::Graphql::Pagination::ExternallyPaginatedArrayConnection
      def self.encode_cursor(name)
        Base64.strict_encode64(name)
      end

      def cursor_for(item)
        self.class.encode_cursor(item.name)
      end
    end

    private

    def backward_pagination?(arguments)
      arguments[:last].present? || arguments[:before].present?
    end

    def page_size(size)
      # rubocop:disable Graphql/Descriptions -- `field` here is the resolver's field, not a field definition
      [size, field.max_page_size].compact.min.clamp(0..)
      # rubocop:enable Graphql/Descriptions
    end

    # @note OpenBao can't page backward, so `last` and `before` slice the full
    #   list in memory, as the connection did before forward pages were bounded.
    def backward_page(secrets, arguments)
      before = decode_cursor(arguments[:before])
      sliced = between_cursors(secrets, decode_cursor(arguments[:after]), before)
      first = page_size(arguments[:first]) if arguments[:first] || !arguments[:last]
      last = page_size(arguments[:last]) if arguments[:last]

      page = sliced
      page = page.first(first) if first
      page = page.last(last) if last

      has_next_page = (first.present? && sliced.size > first) ||
        (before.present? && secrets.any? { |secret| secret.name >= before })
      has_previous_page = last ? sliced.size > last : arguments[:after].present?

      paginated_secrets(page, has_next_page: has_next_page, has_previous_page: has_previous_page)
    end

    def between_cursors(secrets, after, before)
      secrets.select do |secret|
        (after.nil? || secret.name > after) && (before.nil? || secret.name < before)
      end
    end

    def paginated_secrets(secrets, has_next_page:, has_previous_page:)
      if secrets.any?
        start_cursor = Connection.encode_cursor(secrets.first.name)
        end_cursor = Connection.encode_cursor(secrets.last.name)
      end

      Connection.new(Gitlab::Graphql::ExternallyPaginatedArray.new(start_cursor, end_cursor, *secrets,
        has_next_page: has_next_page, has_previous_page: has_previous_page))
    end

    def empty_page
      Connection.new(Gitlab::Graphql::ExternallyPaginatedArray.new(nil, nil,
        has_next_page: false, has_previous_page: false))
    end

    def decode_cursor(cursor)
      return if cursor.blank?

      name = Base64.strict_decode64(cursor).force_encoding(Encoding::UTF_8)
      raise ArgumentError unless name.valid_encoding?

      name
    rescue ArgumentError
      raise Gitlab::Graphql::Errors::ArgumentError, "Invalid page token: #{cursor}"
    end
  end
end
