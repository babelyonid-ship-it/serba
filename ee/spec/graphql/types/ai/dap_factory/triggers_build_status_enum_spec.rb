# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['DapFactoryTriggersBuildStatus'], feature_category: :dap_triggers do
  it 'exposes every ReconcileResult status' do
    expect(described_class.values.values.map(&:value)).to match_array(::Ai::DapFactory::ReconcileResult::STATUSES)
  end
end
