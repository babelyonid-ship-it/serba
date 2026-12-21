# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::DapFactory::TriggersBuildType, feature_category: :dap_triggers do
  include GraphqlHelpers

  specify { expect(described_class.graphql_name).to eq('DapFactoryTriggersBuild') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:status, :version, :finished_at, :retrying, :message, :failures)
  end

  describe '#message' do
    def failed(reason)
      ::Ai::DapFactory::ReconcileResult.new(status: 'failed', version: nil, reason: reason)
    end

    it 'words each reason the worker saves', :aggregate_failures do
      messages = {
        'no_user' => s_('DapSoftwareFactory|The user who started the trigger build no longer exists.'),
        'no_configuration' =>
          s_('DapSoftwareFactory|The Software Factory version could not be read. Publish it again.'),
        'retries_exhausted' => s_('DapSoftwareFactory|The triggers could not be built after several attempts.'),
        'unavailable' =>
          s_('DapSoftwareFactory|The Software Factory is not available for this project. No triggers were changed.'),
        'forbidden' => s_('DapSoftwareFactory|The user cannot manage flow triggers. No triggers were changed.')
      }

      messages.each { |reason, message| expect(resolve_field(:message, failed(reason))).to eq(message) }
    end

    it 'has a generic message for a reason it does not know, or none', :aggregate_failures do
      generic = s_('DapSoftwareFactory|The triggers could not be built.')

      expect(resolve_field(:message, failed('bogus'))).to eq(generic)
      expect(resolve_field(:message, failed(nil))).to eq(generic)
    end

    it 'is nil unless the triggers build failed' do
      result = ::Ai::DapFactory::ReconcileResult.new(status: 'partial', version: nil)

      expect(resolve_field(:message, result)).to be_nil
    end
  end
end
