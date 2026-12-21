# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::FinalRiskAssessment, feature_category: :dap_code_review do
  subject(:assessment) { build_stubbed(:merge_requests_final_risk_assessment) }

  describe 'associations' do
    it { is_expected.to belong_to(:merge_request).required }
    it { is_expected.to belong_to(:duo_workflow).class_name('Ai::DuoWorkflows::Workflow').optional }
  end

  describe 'risk_level' do
    it 'defines risk levels' do
      is_expected.to define_enum_for(:risk_level).with_values(MergeRequests::RiskLevel.values).with_prefix
    end
  end

  describe 'validations' do
    it { is_expected.to be_valid }
    it { is_expected.to validate_presence_of(:merged_at) }
    it { is_expected.to validate_presence_of(:assessed_at) }
    it { is_expected.to validate_presence_of(:criteria) }
    it { is_expected.to validate_presence_of(:results) }
    it { is_expected.to validate_presence_of(:head_sha) }
    it { is_expected.to validate_presence_of(:patch_id_sha) }
    it { is_expected.to validate_presence_of(:criteria_digest) }
    it { is_expected.to validate_presence_of(:schema_version) }
    it { is_expected.to validate_inclusion_of(:schema_version).in_array(described_class::SCHEMA_VERSIONS) }

    it 'validates changed_files_count as a non-negative integer' do
      is_expected.to validate_numericality_of(:changed_files_count).only_integer.is_greater_than_or_equal_to(0)
    end

    it 'rejects more assessed files than changed files', :aggregate_failures do
      assessment.assign_attributes(changed_files_count: 3, assessed_files_count: 4)

      expect(assessment).to be_invalid
      expect(assessment.errors[:assessed_files_count]).to be_present
    end

    it 'rejects results that do not match the schema', :aggregate_failures do
      assessment.results_data = [[0, 2, 5, 'reason']]

      expect(assessment).to be_invalid
      expect(assessment.errors[:results_data]).to be_present
    end
  end

  describe 'sharding key' do
    let_it_be(:merge_request) { create(:merge_request) }

    subject { build(:merge_requests_final_risk_assessment, merge_request: merge_request, project_id: nil) }

    it { is_expected.to populate_sharding_key(:project_id).with(merge_request.project_id) }
  end

  describe 'persistence' do
    let_it_be(:merge_request) { create(:merge_request) }

    it 'keeps one assessment per merge request and merge time, and reads it by both', :aggregate_failures do
      assessment = create(:merge_requests_final_risk_assessment, merge_request: merge_request)
      duplicate = build(:merge_requests_final_risk_assessment, merge_request: merge_request,
        merged_at: assessment.merged_at)

      expect { duplicate.save! }.to raise_error(ActiveRecord::RecordNotUnique)

      recorder = ActiveRecord::QueryRecorder.new { assessment.reload }

      expect(recorder.log.first).to include('"merged_at" =')
      expect(assessment.results_data).to eq([[0, 2, 3, 'Adds a NOT NULL column without a default.']])
    end
  end

  describe 'loose foreign keys' do
    context 'when the project is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:project) }
        let_it_be(:model) do
          create(:merge_requests_final_risk_assessment,
            merge_request: create(:merge_request, source_project: parent))
        end

        let(:lfk_column) { :project_id }
      end
    end

    context 'when the merge request is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:merge_request) }
        let_it_be(:model) { create(:merge_requests_final_risk_assessment, merge_request: parent) }
      end
    end

    context 'when the workflow is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_nullify do
        let_it_be(:parent) { create(:duo_workflows_workflow) }
        let_it_be(:model) { create(:merge_requests_final_risk_assessment, duo_workflow: parent) }
      end
    end
  end
end
