# frozen_string_literal: true

module Gitlab
  module Octokit
    # Connects to the IPs validated by Gitlab::Octokit::UrlValidation instead of resolving
    # the hostname again. The URL keeps the hostname, so SNI and certificate checks still use it.
    class NetHttpAdapter < ::Faraday::Adapter::NetHttp
      def build_connection(env)
        super.tap do |http|
          candidates = env[:gitlab_candidate_addresses]
          http.gitlab_candidate_addresses = candidates

          # Each pinned IP gets its own connect attempt, so a dead IPv6 IP would hold up the IPv4 fallback
          # for Net::HTTP's 60s default.
          if candidates.present? && request_timeout(:open, env[:request]).nil?
            http.open_timeout = Gitlab::HTTP::DEFAULT_TIMEOUT_OPTIONS[:open_timeout]
          end
        end
      end

      # @note Same as the upstream method, but reads the response through Gitlab::HTTP_V2::BufferedIo,
      #   which limits the size of the response headers and the time spent reading them.
      # @see https://github.com/lostisland/faraday-net_http/blob/v3.1.0/lib/faraday/adapter/net_http.rb#L51-L61
      def net_http_connection(env)
        proxy = env[:request][:proxy]
        port = env[:url].port || (env[:url].scheme == 'https' ? 443 : 80)

        if proxy
          Gitlab::HTTP_V2::NetHttpAdapter.new(env[:url].hostname, port,
            proxy[:uri].hostname, proxy[:uri].port, proxy[:user], proxy[:password])
        else
          Gitlab::HTTP_V2::NetHttpAdapter.new(env[:url].hostname, port, nil)
        end
      end
    end
  end
end
