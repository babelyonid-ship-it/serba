# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Instrumentation::IamService, feature_category: :system_access do
  describe '.payload', :request_store do
    subject(:payload) { described_class.payload }

    context 'when no call was recorded' do
      it { is_expected.to eq({}) }
    end

    context 'when calls were recorded' do
      before do
        described_class.add_call(duration: 0.1)
        described_class.add_call(duration: 0.25)
      end

      it { is_expected.to eq(iam_service_calls: 2, iam_service_duration_s: 0.35) }
    end
  end
end
