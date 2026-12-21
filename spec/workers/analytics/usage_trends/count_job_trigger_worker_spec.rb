# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Analytics::UsageTrends::CountJobTriggerWorker, feature_category: :devops_reports do
  subject(:worker) { described_class.new }

  it_behaves_like 'an idempotent worker'

  context 'when triggering a job for each measurement identifier' do
    let(:expected_count) { Analytics::UsageTrends::Measurement.identifier_query_mapping.keys.size }

    it 'triggers CounterJobWorker jobs' do
      worker.perform

      expect(Analytics::UsageTrends::CounterJobWorker.jobs.count).to eq(expected_count)
    end
  end
end
