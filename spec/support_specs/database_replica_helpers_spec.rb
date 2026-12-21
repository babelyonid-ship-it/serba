# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DatabaseReplicaHelpers, feature_category: :database do
  describe '#replace_load_balancer', :database_replica do
    let(:host) { ApplicationRecord.connection_db_config.configuration_hash[:host] }

    it 'replaces the load balancer of the base model', :aggregate_failures do
      replace_load_balancer(ApplicationRecord, hosts: [host, host])

      expect(ApplicationRecord.load_balancer.host_list.hosts.length).to eq(2)
      expect(Project.load_balancer).to equal(ApplicationRecord.load_balancer)
      expect(described_class.models_with_own_load_balancer).not_to include(ApplicationRecord)
    end

    it 'raises for a model that does not use the load balancer of a base model' do
      model = Class.new { def self.load_balancer; end }

      expect { replace_load_balancer(model, hosts: [host]) }.to raise_error(ArgumentError)
    end
  end

  describe '.models_with_own_load_balancer' do
    it 'returns the model that set its own load balancer, not its subclasses' do
      model = Class.new(ApplicationRecord)
      subclass = Class.new(model)
      model.load_balancer = Gitlab::Database::LoadBalancing::LoadBalancer.new(
        ApplicationRecord.load_balancer.configuration
      )

      expect(described_class.models_with_own_load_balancer).to include(model).and exclude(subclass)
    end
  end

  describe '.raise_on_leaked_load_balancers' do
    let(:model) { stub_const('LeakyModel', Class.new(ApplicationRecord)) }

    def give_own_load_balancer(model)
      model.load_balancer = Gitlab::Database::LoadBalancing::LoadBalancer.new(
        ApplicationRecord.load_balancer.configuration
      )
    end

    it 'raises naming a model that gained its own load balancer' do
      models_before = described_class.models_with_own_load_balancer
      give_own_load_balancer(model)

      expect { described_class.raise_on_leaked_load_balancers(models_before) }
        .to raise_error(/LeakyModel kept a load balancer.*Use `replace_load_balancer/)
    end

    it 'does not raise for a model that had its own load balancer before' do
      give_own_load_balancer(model)
      models_before = described_class.models_with_own_load_balancer

      expect { described_class.raise_on_leaked_load_balancers(models_before) }.not_to raise_error
    end
  end
end
