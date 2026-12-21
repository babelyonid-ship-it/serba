# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::JobInjection::Builder, feature_category: :dependency_firewall do
  let(:project) { instance_double(Project) }

  it 'cannot be built itself, only through a subclass' do
    expect { described_class.new(project) }.to raise_error(Gitlab::AbstractMethodError)
  end

  describe 'a subclass that does not say what it needs' do
    let(:builder_class) { Class.new(described_class) }

    it 'can be built', :aggregate_failures do
      expect { builder_class.new(project) }.not_to raise_error
    end

    it 'must say whether its flags are on' do
      expect { builder_class.new(project).send(:enabled?) }.to raise_error(Gitlab::AbstractMethodError)
    end

    it 'must say what it builds' do
      expect { builder_class.new(project).send(:build_scripts) }.to raise_error(Gitlab::AbstractMethodError)
    end
  end
end
