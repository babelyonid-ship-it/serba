# frozen_string_literal: true

module RedisHelpers
  SUITE_FLUSH_ATTEMPTS = 3

  Gitlab::Redis::ALL_CLASSES.each do |instance_class|
    define_method("redis_#{instance_class.store_name.underscore}_cleanup!") do
      instance_class.with(&:flushdb)
    end
  end

  # @note Retry slow first connections; a failure here ends the job early.
  def self.flush_for_suite(instance_class, attempts: SUITE_FLUSH_ATTEMPTS, wait: 1)
    attempt = 1

    begin
      instance_class.with(&:flushdb)
    rescue ::Redis::BaseError => e
      raise unless attempt < attempts && connection_error?(e)

      warn "Flushing #{instance_class.store_name} Redis failed on attempt #{attempt} of #{attempts}, " \
        "retrying: #{e.class}: #{e.message}"
      sleep(wait * attempt)
      attempt += 1
      retry
    end
  end

  # @note The cluster client keeps a node error it cannot map as it is, so a RedisClient error can be nested here.
  def self.connection_error?(error)
    case error
    when ::Redis::Cluster::CommandErrorCollection
      error.errors.values.all? { |node_error| connection_error?(node_error) }
    when ::Redis::BaseConnectionError, ::Redis::Cluster::InitialSetupError, ::RedisClient::ConnectionError
      true
    else
      false
    end
  end

  # @note Uses `resque.yml` regardless of `config/redis.yml.example`, so specs can test against a standalone
  #   Redis even if Cache and SharedState are using Redis Cluster. We do not use queue as it does not
  #   perform redis cluster validations.
  def define_helper_redis_store_class(store_name = "Workhorse")
    Class.new(Gitlab::Redis::Wrapper) do
      define_singleton_method(:name) { store_name }

      def config_file_name
        config_file_name = "spec/fixtures/config/redis_new_format_host.yml"
        Rails.root.join(config_file_name).to_s
      end
    end
  end

  def create_redis_store(options, extras = {})
    ::Redis::Store.new(options.merge(extras))
  end
end
