# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Concerns::GovernedLookups, feature_category: :mcp_server do
  let(:store) { Mcp::Tools::Concerns::GovernedLookups::Store.new }
  let(:project) { build_stubbed(:project) }

  describe 'Store' do
    it 'returns the recorded container without running the lookup' do
      store.record(::Project, 'group/project', project)

      expect(store.fetch(::Project, 'group/project') { raise 'looked up again' }).to eq(project)
    end

    it 'returns a recorded miss without running the lookup' do
      store.record(::Project, 'group/missing', nil)

      expect(store.fetch(::Project, 'group/missing') { raise 'looked up again' }).to be_nil
    end

    it 'runs the lookup for an identifier it has not recorded' do
      expect(store.fetch(::Project, 'group/other') { project }).to eq(project)
    end

    it 'keys numeric identifiers by their string form' do
      store.record(::Project, 42, project)

      expect(store.fetch(::Project, '42') { raise 'looked up again' }).to eq(project)
    end

    it 'is empty until something is recorded', :aggregate_failures do
      expect(store).to be_empty

      store.record(::Project, 'group/missing', nil)

      expect(store).not_to be_empty
    end

    it 'keeps projects and groups apart' do
      store.record(::Project, 'shared/path', project)

      expect(store.fetch(::Group, 'shared/path') { :looked_up }).to eq(:looked_up)
    end
  end

  describe '#governed_record' do
    let(:holder) { Class.new { include Mcp::Tools::Concerns::GovernedLookups }.new }

    it 'looks the record up once and records it, including a miss', :aggregate_failures do
      expect(holder.governed_record(::Project, '1') { project }).to eq(project)
      expect(holder.governed_record(::Project, '1') { raise 'looked up again' }).to eq(project)
      expect(holder.governed_record(::Project, '2') { nil }).to be_nil
      expect(holder.governed_record(::Project, '2') { raise 'looked up again' }).to be_nil
    end
  end

  describe '#expose_governed_lookups' do
    let(:holder) { Class.new { include Mcp::Tools::Concerns::GovernedLookups }.new }
    let(:env) { {} }
    let(:request) { instance_double(Rack::Request, env: env) }

    it 'puts recorded lookups in the request env' do
      holder.governed_lookups.record(::Project, '1', nil)

      holder.expose_governed_lookups(request)

      expect(env[described_class::ENV_KEY]).to equal(holder.governed_lookups)
    end

    it 'does not touch the request when nothing was recorded' do
      strict_request = instance_double(Rack::Request)

      expect { holder.expose_governed_lookups(strict_request) }.not_to raise_error
    end

    it 'does nothing without a request' do
      holder.governed_lookups.record(::Project, '1', nil)

      expect { holder.expose_governed_lookups(nil) }.not_to raise_error
    end
  end

  describe '#governed_lookups' do
    it 'keeps one store per instance' do
      holder = Class.new { include Mcp::Tools::Concerns::GovernedLookups }.new

      expect(holder.governed_lookups).to equal(holder.governed_lookups)
    end
  end
end
