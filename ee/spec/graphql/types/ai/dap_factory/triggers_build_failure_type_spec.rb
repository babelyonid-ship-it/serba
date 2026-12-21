# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::DapFactory::TriggersBuildFailureType, feature_category: :dap_triggers do
  include GraphqlHelpers

  specify { expect(described_class.graphql_name).to eq('DapFactoryTriggersBuildFailure') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:key, :stage, :reason, :message, :trigger_paused)
  end

  describe '#message' do
    it 'words a flow that is not enabled' do
      failure = { 'reason' => 'flow_not_enabled', 'flow' => 'relay', 'message' => nil }

      expect(resolve_field(:message, failure))
        .to eq(format(s_('DapSoftwareFactory|%{flow} cannot run in this project.'), flow: 'relay'))
    end

    it 'keeps a message from the flow trigger services as it is' do
      failure = { 'reason' => 'service_unavailable', 'message' => 'Duo Workflow Service is unavailable' }

      expect(resolve_field(:message, failure)).to eq('Duo Workflow Service is unavailable')
    end

    it 'keeps the saved message of a failure saved with no flow' do
      failure = { 'reason' => 'flow_not_enabled', 'message' => 'relay cannot run in this project.' }

      expect(resolve_field(:message, failure)).to eq('relay cannot run in this project.')
    end
  end

  describe '#trigger_paused' do
    it 'is false for a failure saved without it' do
      expect(resolve_field(:trigger_paused, { 'reason' => 'validation_error' })).to be(false)
    end
  end
end
