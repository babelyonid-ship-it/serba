# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Ci::PipelineArtifacts::CreateQualityReportWorker, feature_category: :code_quality do
  describe '#perform' do
    subject(:perform_worker) { described_class.new.perform(pipeline_id) }

    context 'when pipeline exists' do
      let(:pipeline) { create(:ci_pipeline, :with_codequality_reports) }
      let(:pipeline_id) { pipeline.id }

      it 'calls pipeline codequality report service' do
        expect_next_instance_of(::Ci::PipelineArtifacts::CreateCodeQualityMrDiffReportService) do |quality_report_service|
          expect(quality_report_service).to receive(:execute)
        end

        perform_worker
      end

      it_behaves_like 'an idempotent worker' do
        let(:job_args) { pipeline_id }

        it 'does not create another pipeline artifact if already has one' do
          expect { perform_idempotent_work }.not_to change { pipeline.pipeline_artifacts.count }
        end
      end
    end

    context 'when pipeline does not exist' do
      let(:pipeline_id) { non_existing_record_id }

      it 'does not call pipeline codequality report service' do
        expect(Ci::PipelineArtifacts::CreateCodeQualityMrDiffReportService).not_to receive(:execute)

        perform_worker
      end
    end
  end
end
