# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::JobInjection::Processor, feature_category: :dependency_firewall do
  let(:config) { { build: { script: ['make'], before_script: ['setup'], after_script: ['teardown'] } } }

  it 'cannot be built itself, only through a subclass' do
    expect { described_class.new(config) }.to raise_error(Gitlab::AbstractMethodError)
  end

  describe 'a subclass' do
    let(:processor_class) { Class.new(described_class) }

    it 'adds nothing when it has nothing to add', :aggregate_failures do
      processed = processor_class.new(config).perform

      expect(processed[:build]).to include(before_script: ['setup'], after_script: ['teardown'])
    end

    it 'puts its before_script first and its after_script last', :aggregate_failures do
      processed = processor_class.new(config, before_script: ['first'], after_script: ['last']).perform

      expect(processed[:build]).to include(before_script: %w[first setup], after_script: %w[teardown last])
    end

    it 'leaves the other script alone when it adds only one', :aggregate_failures do
      before_only = processor_class.new(config.deep_dup, before_script: ['first']).perform
      after_only = processor_class.new(config.deep_dup, after_script: ['last']).perform

      expect(before_only[:build]).to include(before_script: %w[first setup], after_script: ['teardown'])
      expect(after_only[:build]).to include(before_script: ['setup'], after_script: %w[teardown last])
    end

    it 'leaves a job without a script alone', :aggregate_failures do
      processed = processor_class.new({ downstream: { trigger: 'group/other' } }, before_script: ['first']).perform

      expect(processed).to eq(downstream: { trigger: 'group/other' })
    end
  end
end
