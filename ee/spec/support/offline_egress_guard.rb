# frozen_string_literal: true

# Fails an example that resolves or requests a GitLab cloud host on an offline cloud licence, or resolves
# the version host with the version check off. Service Ping shares that host, so HTTP is not checked for it.
# Off unless OFFLINE_EGRESS_GUARD=1. A spec that expects the call tags itself :allow_offline_egress. In
# before_all and let_it_be, which run before any example, the tag goes on the example group instead.
module OfflineEgressGuard
  OfflineEgressError = Class.new(Exception) # rubocop:disable Lint/InheritException -- must not be rescued by StandardError

  CLOUD_HOSTS = %w[
    cloud.gitlab.com
    cloud.staging.gitlab.com
    customers.gitlab.com
    customers.staging.gitlab.com
  ].freeze

  CLOUD_HOST_PATTERNS = [/\.runway\.gitlab\.net\z/].freeze
  APP_FRAME = %r{\A(ee/)?(app|lib)/}
  RESOLVER_FRAME = %r{offline_egress_guard|(ee/)?lib/gitlab/(ai_gateway|duo_workflow/client|telemetry_endpoint|http)}
  SPEC_FRAME = %r{\A(ee/)?spec/}

  RESOLVER_METHODS = {
    'Gitlab::AiGateway' => %i[cloud_connector_url cloud_connector_auth_url],
    'Gitlab::DuoWorkflow::Client' => %i[cloud_connected_url],
    'Gitlab::TelemetryEndpoint' => %i[version_check_url]
  }.freeze

  OFFLINE_REASON = "An instance with an offline cloud licence must not resolve or call a GitLab cloud host."
  VERSION_REASON = "An instance with the version check off must not call the version host."

  class << self
    attr_accessor :group_metadata, :track_groups

    def enabled?
      Gitlab::Utils.to_boolean(ENV['OFFLINE_EGRESS_GUARD'], default: false)
    end

    def tracking_groups?
      track_groups || enabled?
    end

    def check!(url, source, via: 'resolver')
      host = host_of(url)
      reason = host && violation(host, via)
      raise_error(url, source, via, reason) if reason

      url
    end

    def host_of(url)
      string = url.to_s
      return if string.empty?

      URI.parse(string.include?('://') ? string : "tcp://#{string}").host
    rescue URI::InvalidURIError
      nil
    end

    def violation(host, via)
      return if allowed_by_metadata?
      return OFFLINE_REASON if cloud_host?(host) && offline?

      VERSION_REASON if via == 'resolver' && version_host?(host) && !version_check_enabled?
    end

    def cloud_host?(host)
      CLOUD_HOSTS.include?(host) || CLOUD_HOST_PATTERNS.any? { |pattern| pattern.match?(host) } ||
        host == host_of(Gitlab.config.cloud_connector.base_url)
    end

    def version_host?(host)
      [Gitlab::TelemetryEndpoint::PRODUCTION_URL, Gitlab::TelemetryEndpoint::STAGING_URL].any? do |url|
        host == host_of(url)
      end
    end

    def offline?
      !!License.current&.offline_cloud_license?
    rescue StandardError
      false
    end

    def version_check_enabled?
      Gitlab::CurrentSettings.version_check_enabled
    rescue StandardError
      true
    end

    def allowed_by_metadata?
      !!(RSpec.current_example&.metadata || group_metadata)&.[](:allow_offline_egress)
    end

    def raise_error(url, source, via, reason)
      raise OfflineEgressError,
        "Offline egress guard: #{via} reached #{url} (#{source}) from #{first_app_frame} " \
          "in #{location}. " \
          "#{reason} #{tag_hint}"
    end

    def tag_hint
      return 'A tag has no effect on a call from another thread.' unless
        RSpec.current_example || group_metadata

      "If this spec legitimately expects it, tag it :allow_offline_egress " \
        "(the example group, when the call is in before_all or let_it_be)."
    end

    def location
      example = RSpec.current_example
      return "example #{example.location}" if example

      return "a hook of the group at #{group_metadata[:location]}" if group_metadata

      "a thread other than the example's"
    end

    def first_app_frame
      root = Rails.root.to_s
      frames = caller_locations(1, 80).select { |frame| frame.path.start_with?(root) }
        .map { |frame| [frame.path.sub("#{root}/", ''), frame.lineno] }
        .reject { |path, _| path.match?(RESOLVER_FRAME) }
      frame = frames.find { |path, _| path.match?(APP_FRAME) } || frames.find { |path, _| path.match?(SPEC_FRAME) }
      frame ? frame.join(':') : 'unknown'
    end

    def resolver_for(methods)
      Module.new do
        methods.each do |name|
          define_method(name) do |*args, **kwargs, &block|
            OfflineEgressGuard.check!(super(*args, **kwargs, &block), "#{self}.#{name}")
          end
        end
      end
    end

    def install!
      install_group_tracking!
      install_resolvers!
      install_webmock!
    end

    def install_group_tracking!
      RSpec::Core::ExampleGroup.singleton_class.prepend(GroupTracking)
    end

    def install_resolvers!
      RESOLVER_METHODS.each do |target, methods|
        target.constantize.singleton_class.prepend(resolver_for(methods))
      end
    end

    def install_webmock!
      WebMock.globally_stub_request(:before_local_stubs) do |request|
        check!(request.uri.to_s, "#{request.method.to_s.upcase} #{request.uri.host}", via: 'http')
        nil
      end
    end
  end
end

# before_all, let_it_be and after_all run in context hooks, where RSpec has no current example, so this records
# the group while they run. A config-level before(:context) would reach only top-level groups.
# install! prepends it, so a run without OFFLINE_EGRESS_GUARD leaves RSpec's runner alone.
module OfflineEgressGuard
  module GroupTracking
    def run_before_context_hooks(...)
      OfflineEgressGuard.group_metadata = metadata if OfflineEgressGuard.tracking_groups?
      super
    ensure
      OfflineEgressGuard.group_metadata = nil
    end

    def run_after_context_hooks(...)
      OfflineEgressGuard.group_metadata = metadata if OfflineEgressGuard.tracking_groups?
      super
    ensure
      OfflineEgressGuard.group_metadata = nil
    end
  end
end

RSpec.configure do |config|
  config.before(:suite) do
    OfflineEgressGuard.install! if OfflineEgressGuard.enabled?
  end
end
