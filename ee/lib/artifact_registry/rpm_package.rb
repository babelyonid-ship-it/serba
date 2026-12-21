# frozen_string_literal: true

module ArtifactRegistry
  class RpmPackage < ValueObject
    include TimeCoercion

    expose_attribute :id, :name, :versions_count

    def last_downloaded_at
      parse_time(@attributes['last_downloaded_at'])
    end

    # @note Whole list or nil, unlike Manifest#string_list: a partial list would read as complete
    #   in a `[String!]` field.
    def architectures
      value = @attributes['architectures']
      value if value.is_a?(Array) && value.all?(String)
    end
  end
end
