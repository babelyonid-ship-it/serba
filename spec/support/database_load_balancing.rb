# frozen_string_literal: true

module DatabaseReplicaHelpers
  def self.install_load_balancer(model, hosts)
    config = Gitlab::Database::LoadBalancing::Configuration.new(model, hosts)

    model.load_balancer = Gitlab::Database::LoadBalancing::LoadBalancer.new(config)
    model.sticking = Gitlab::Database::LoadBalancing::Sticking.new(model.load_balancer)
    model.connection_proxy = Gitlab::Database::LoadBalancing::ConnectionProxy.new(model.load_balancer)
  end

  def self.models_with_own_load_balancer
    base_models = Gitlab::Database::LoadBalancing.base_models
    base_balancers = base_models.map(&:load_balancer)

    models = base_models.flat_map(&:descendants).select do |model|
      model.respond_to?(:load_balancer) &&
        base_balancers.none? { |balancer| balancer.equal?(model.load_balancer) }
    end.to_set

    models.reject { |model| models.include?(model.superclass) }
  end

  def self.raise_on_leaked_load_balancers(models_before)
    leaked_models = models_with_own_load_balancer - models_before.to_a
    return if leaked_models.empty?

    raise "#{leaked_models.join(', ')} kept a load balancer that the :database_replica hook cannot " \
      "restore, so later examples use it. Use `replace_load_balancer(model, hosts:)` instead."
  end

  def replace_load_balancer(model, hosts:)
    base_model = Gitlab::Database::LoadBalancing.base_models.find do |base|
      base.load_balancer.equal?(model.load_balancer)
    end

    raise ArgumentError, "#{model} does not use the load balancer of a base model" unless base_model

    base_model.load_balancer.disconnect!(timeout: 0)
    DatabaseReplicaHelpers.install_load_balancer(base_model, hosts)
  end
end

RSpec.configure do |config|
  config.include DatabaseReplicaHelpers, :database_replica

  config.around(:each, :database_replica) do |example|
    old_proxies = {}
    models_with_own_load_balancer = DatabaseReplicaHelpers.models_with_own_load_balancer

    Gitlab::Database::LoadBalancing.base_models.each do |model|
      old_proxies[model] = [model.load_balancer, model.connection_proxy, model.sticking]

      DatabaseReplicaHelpers.install_load_balancer(model, [model.connection_db_config.configuration_hash[:host]])
    end

    Gitlab::Database::LoadBalancing::SessionMap.clear_session
    redis_shared_state_cleanup!

    example.run

    Gitlab::Database::LoadBalancing.base_models.each do |model|
      model.load_balancer.disconnect!(timeout: 0)
    end

    Gitlab::Database::LoadBalancing::SessionMap.clear_session
    redis_shared_state_cleanup!

    old_proxies.each do |model, proxy|
      model.load_balancer, model.connection_proxy, model.sticking = proxy
    end

    DatabaseReplicaHelpers.raise_on_leaked_load_balancers(models_with_own_load_balancer)
  end
end
