# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['DuoWorkflowStatusGroup'], feature_category: :duo_agent_platform do
  it 'has specific fields' do
    expect(described_class.values.keys).to match_array(%w[
      ACTIVE PAUSED AWAITING_INPUT COMPLETED FAILED CANCELED
    ])
  end

  it 'lists the statuses of each group in its description' do
    expect(described_class.values['COMPLETED'].description)
      .to eq('Agent answered or completed its work. Statuses: `FINISHED` and `IDLE`.')
    expect(described_class.values['AWAITING_INPUT'].description).to eq(
      'Session waits for a user to answer or approve. ' \
        'Statuses: `INPUT_REQUIRED`, `PLAN_APPROVAL_REQUIRED`, and `TOOL_CALL_APPROVAL_REQUIRED`.'
    )
  end

  it 'uses the singular label for a group with one status' do
    expect(described_class.values['CANCELED'].description)
      .to eq('Session was stopped before it finished. Status: `STOPPED`.')
  end
end
