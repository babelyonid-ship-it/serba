# frozen_string_literal: true

module Gitlab
  module Ci
    module Catalog
      module Bundle
        # Reads the bundled components API of the default organization through this
        # instance's own URL, where the HTTP router sends it to the cell that serves it.
        # Requests carry no credentials: a token can make the router pick another cell.
        class SyncClient
          API_PATH = '/api/v4/ci/catalog/bundled_components'
          PER_PAGE = 100
          MAX_LIST_PAGES = 1_000
          TIMEOUT = 30.seconds

          RequestError = Class.new(StandardError)
          RateLimitedError = Class.new(RequestError)

          def initialize(base_url: ::Gitlab.config.gitlab.url)
            @base_url = base_url
          end

          # @raise [RequestError] when any page fails, so a partial list is never returned
          def list_components
            components = []
            cursor = nil

            MAX_LIST_PAGES.times do
              response = get('', pagination: 'keyset', per_page: PER_PAGE, cursor: cursor)
              components.concat(parse(response, Array))
              cursor = response.headers['x-next-cursor']

              return components if cursor.blank?
            end

            raise RequestError, "List has more than #{MAX_LIST_PAGES} pages"
          end

          def fetch_version(server_fqdn:, full_path:, semver:)
            parse(get('/version', server_fqdn: server_fqdn, full_path: full_path, semver: semver), Hash)
          end

          def fetch_component(server_fqdn:, full_path:, semver:, name:)
            response = get('/component', server_fqdn: server_fqdn, full_path: full_path, semver: semver, name: name)

            parse(response, Hash)
          end

          private

          attr_reader :base_url

          def get(path, query)
            response = ::Gitlab::HTTP.get(
              "#{base_url}#{API_PATH}#{path}",
              query: query.compact,
              follow_redirects: false,
              # The URL is this instance's own configured URL, never user input.
              allow_local_requests: true,
              timeout: TIMEOUT
            )

            raise RateLimitedError, "#{API_PATH}#{path} is rate limited" if response.code == 429
            raise RequestError, "#{API_PATH}#{path} returned #{response.code}" unless response.code == 200

            response
          rescue *::Gitlab::HTTP::HTTP_ERRORS => e
            raise RequestError, e.message
          end

          def parse(response, type)
            body = ::Gitlab::Json::SafeParser.parse(response.body)
            raise RequestError, "#{API_PATH} returned an unexpected body" unless body.is_a?(type)

            body
          rescue JSON::ParserError
            raise RequestError, "#{API_PATH} returned invalid JSON"
          end
        end
      end
    end
  end
end
