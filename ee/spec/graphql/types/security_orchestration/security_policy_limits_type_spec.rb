# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['SecurityPolicyLimits'], feature_category: :security_policy_management do
  specify { expect(described_class.graphql_name).to eq('SecurityPolicyLimits') }

  specify { expect(described_class).to require_graphql_authorizations(:read_security_orchestration_policies) }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(
      :scan_execution, :approval, :pipeline_execution, :vulnerability_management
    ).only
  end

  describe 'field types' do
    specify do
      expect(described_class.fields['scanExecution'])
        .to have_non_null_graphql_type(Types::SecurityOrchestration::ScanExecutionPolicyLimitsType)
    end

    where(:field_name) { %w[approval pipelineExecution vulnerabilityManagement] }

    with_them do
      specify do
        expect(described_class.fields[field_name])
          .to have_non_null_graphql_type(Types::SecurityOrchestration::SecurityPolicyTypeLimitsType)
      end
    end
  end
end
