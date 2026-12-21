# frozen_string_literal: true

module Gitlab
  module Ci
    module Catalog
      module Bundle
        # Rewrites relative links in a bundled readme to absolute URLs on its source project.
        #
        # @note A bundled version has no project on the cell, so relative links would resolve against the catalog
        #   page. Sources are public while they are served, so the links work from any cell.
        #
        # Context options:
        #   :bundled_readme_source - Hash with :server_fqdn, :full_path and :ref (the release tag)
        class ReadmeLinkFilter < ::Banzai::Filter::BaseRelativeLinkFilter
          # Attributes whose targets are embedded rather than followed, so they need the raw file.
          EMBEDDED_ATTRIBUTES = %w[src data-src].freeze
          UPLOADS_PREFIX = '/uploads/'

          def call
            linkable_attributes.each { |attr| rewrite(attr) }

            doc
          end

          def validate
            needs :bundled_readme_source
          end

          private

          def rewrite(html_attr)
            uri = Addressable::URI.parse(html_attr.value)
            return unless uri.relative? && uri.path.present?

            absolute = absolute_uri(uri, embedded: EMBEDDED_ATTRIBUTES.include?(html_attr.name)).to_s

            preserve_original_link(html_attr, html_attr.parent)
            html_attr.value = absolute
          rescue URI::Error, Addressable::URI::InvalidURIError
            # noop
          end

          def absolute_uri(uri, embedded:)
            path = repository_path(uri.path)
            escaped_path = Addressable::URI.encode_component(path, Addressable::URI::CharacterClasses::PATH)
            source_path = if uri.path.start_with?(UPLOADS_PREFIX)
                            escaped_path
                          else
                            ['-', embedded ? 'raw' : 'blob', escape(source[:ref]), escaped_path].join('/')
                          end

            Addressable::URI.parse("https://#{source[:server_fqdn]}").tap do |absolute|
              absolute.path = "#{absolute.path.chomp('/')}/#{source[:full_path]}/#{source_path}".chomp('/')
              absolute.query = uri.query
              absolute.fragment = uri.fragment
            end
          end

          # @note The readme sits at the repository root, so `../` can't leave it and `/` is the root itself.
          def repository_path(path)
            unescape_and_scrub_uri(path).split('/').each_with_object([]) do |segment, parts|
              case segment
              when '', '.' then next
              when '..' then parts.pop
              else parts << segment
              end
            end.join('/')
          end

          def escape(ref)
            Addressable::URI.encode_component(ref, Addressable::URI::CharacterClasses::UNRESERVED)
          end

          def source
            context[:bundled_readme_source]
          end
        end
      end
    end
  end
end
