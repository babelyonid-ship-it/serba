# frozen_string_literal: true

module Gitlab
  module Rspack
    class Manifest
      # Raised if we can't read our Rspack manifest for whatever reason
      class ManifestLoadError < StandardError
        def initialize(message, orig)
          super "#{message}\n\n(original error #{orig.class.name}: #{orig})"
        end
      end

      # Raised if Rspack couldn't build one of your entry points
      class CompileError < StandardError
        def initialize(errors)
          super "Error in Rspack compile, details follow below:\n#{errors.join("\n\n")}"
        end
      end

      # Raised if a supplied entry point does not exist in the Rspack manifest
      AssetMissingError = Class.new(StandardError)

      MANIFEST_FILENAME = 'manifest.rspack.json'

      class << self
        include Gitlab::Utils::StrongMemoize

        def entrypoint_paths(source)
          data = manifest
          raise CompileError, data["errors"] unless manifest_bundled?(data)

          entrypoint = data["entrypoints"][source]
          if entrypoint && entrypoint["assets"]
            # Can be either a string or an array of strings.
            # Do not include source maps as they are not javascript
            [entrypoint["assets"]].flatten.reject { |p| p =~ /.*\.map$/ }.map do |p|
              "/#{Gitlab.config.webpack.public_path}/#{p}"
            end
          else
            raise AssetMissingError, "Can't find asset '#{source}' in Rspack manifest"
          end
        end

        def asset_paths(source)
          data = manifest
          raise CompileError, data["errors"] unless manifest_bundled?(data)

          paths = data["assetsByChunkName"][source]
          if paths
            # Can be either a string or an array of strings.
            # Do not include source maps as they are not javascript
            [paths].flatten.reject { |p| p =~ /.*\.map$/ }.map do |p|
              "/#{Gitlab.config.webpack.public_path}/#{p}"
            end
          else
            raise AssetMissingError, "Can't find entry point '#{source}' in Rspack manifest"
          end
        end

        def clear_manifest!
          clear_memoization(:static_manifest)
        end

        private

        def manifest_bundled?(data)
          !data["errors"].any? { |error| error.include? "Module build failed" }
        end

        def manifest
          if Gitlab.config.webpack.dev_server.enabled
            # Only cache at request level if we're in dev server mode, manifest may change
            Gitlab::SafeRequestStore.fetch(:rspack_manifest) { load_manifest }
          else
            static_manifest
          end
        end

        # @note JSON loading and parsing is expensive, so the manifest is cached at class level.
        def static_manifest
          load_manifest
        end
        strong_memoize_attr :static_manifest

        def load_manifest
          data = Gitlab::Rspack::FileLoader.load(MANIFEST_FILENAME)

          # We intentionally use Gitlab::Json.parse here (not SafeParser) because
          # the Rspack manifest can exceed the memory limits enforced by SafeParser.
          Gitlab::Json.parse(data) # rubocop:disable Gitlab/JsonSafeParse -- Manifest can exceed SafeParser memory limits
        rescue Gitlab::Rspack::FileLoader::StaticLoadError => e
          raise ManifestLoadError.new("Could not load compiled manifest from #{e.uri}.\n\nHave you run `rake gitlab:assets:compile`?", e.original_error)
        rescue Gitlab::Rspack::FileLoader::DevServerSSLError => e
          ssl_status = Gitlab.config.webpack.dev_server.https ? ' over SSL' : ''
          raise ManifestLoadError.new("Could not connect to the rspack dev server at #{e.uri}#{ssl_status}.\n\nIs SSL enabled? Check that settings in `gitlab.yml` and the rspack dev server match.", e.original_error)
        rescue Gitlab::Rspack::FileLoader::DevServerLoadError => e
          raise ManifestLoadError.new("Could not load manifest from the rspack dev server at #{e.uri}.\n\nIs it running? Try running `gdk status rspack` or `gdk tail rspack`.", e.original_error)
        end
      end
    end
  end
end
