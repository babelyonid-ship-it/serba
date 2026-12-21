# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::RiskAssessment, feature_category: :dap_code_review do
  using RSpec::Parameterized::TableSyntax

  subject(:risk_assessment) { build_stubbed(:merge_requests_risk_assessment) }

  describe 'associations' do
    it { is_expected.to belong_to(:merge_request).required }
    it { is_expected.to belong_to(:duo_workflow).class_name('Ai::DuoWorkflows::Workflow').optional }
  end

  describe 'risk_level' do
    it 'defines risk levels' do
      is_expected.to define_enum_for(:risk_level).with_values(MergeRequests::RiskLevel.values).with_prefix
    end
  end

  describe 'failure_reason' do
    it 'defines the failure reasons of MergeRequests::RiskAssessmentFailureReason' do
      is_expected.to define_enum_for(:failure_reason)
        .with_values(MergeRequests::RiskAssessmentFailureReason.values).with_prefix
    end
  end

  describe 'status' do
    it 'defines the statuses of MergeRequests::RiskAssessmentStatus' do
      states = described_class.state_machines[:status].states.to_h { |state| [state.name, state.value] }

      expect(states).to eq(MergeRequests::RiskAssessmentStatus.values)
    end

    it 'starts running' do
      expect(described_class.new).to be_running
    end
  end

  describe 'validations' do
    it { is_expected.to be_valid }
    it { is_expected.to validate_presence_of(:head_sha) }
    it { is_expected.to validate_presence_of(:criteria_digest) }
    it { is_expected.to validate_presence_of(:criteria) }
    it { is_expected.to validate_presence_of(:schema_version) }
    it { is_expected.to validate_length_of(:head_sha).is_at_most(64) }
    it { is_expected.to validate_length_of(:patch_id_sha).is_at_most(64).allow_nil }
    it { is_expected.to validate_inclusion_of(:schema_version).in_array(described_class::SCHEMA_VERSIONS) }

    it 'validates changed_files_count as a non-negative integer' do
      is_expected.to validate_numericality_of(:changed_files_count)
        .only_integer.is_greater_than_or_equal_to(0).allow_nil
    end

    it 'rejects more assessed files than changed files', :aggregate_failures do
      risk_assessment.assign_attributes(changed_files_count: 3, assessed_files_count: 4)

      expect(risk_assessment).to be_invalid
      expect(risk_assessment.errors[:assessed_files_count]).to be_present
    end

    it 'accepts an assessed count without a changed count' do
      risk_assessment.assign_attributes(changed_files_count: nil, assessed_files_count: 4)

      expect(risk_assessment).to be_valid
    end

    it { is_expected.to validate_absence_of(:failure_reason) }

    context 'when failed' do
      subject(:risk_assessment) { build_stubbed(:merge_requests_risk_assessment, :failed) }

      it { is_expected.to be_valid }
      it { is_expected.to validate_presence_of(:failure_reason) }
    end

    context 'when completed' do
      subject(:risk_assessment) { build_stubbed(:merge_requests_risk_assessment, :completed) }

      it { is_expected.to be_valid }
      it { is_expected.to validate_absence_of(:failure_reason) }
      it { is_expected.to validate_presence_of(:results) }
      it { is_expected.to validate_presence_of(:changed_files_count) }
      it { is_expected.to validate_presence_of(:assessed_files_count) }
      it { is_expected.to validate_presence_of(:completed_at) }

      it 'accepts a risk assessment that assessed no area' do
        risk_assessment.assign_attributes(results_data: [], risk_level: nil, assessed_files_count: 0)

        expect(risk_assessment).to be_valid
      end
    end

    describe '#criteria_data' do
      let(:sha) { Digest::SHA256.hexdigest('criteria') }

      it 'accepts files of every layer and areas with errors' do
        risk_assessment.criteria_data = [
          [[0, 1, sha], [1, 2, sha], [1, 3, sha], [2, 4, Digest::SHA256.hexdigest('criteria')]],
          [['db', 1, 3, [], 2], [nil, 2, nil, ["'name' is missing"], nil]]
        ]

        expect(risk_assessment).to be_valid
      end

      where(:criteria_data) do
        [
          [[[]]],
          [[[[3, 1, Digest::SHA256.hexdigest('criteria')]], []]],
          [[[[2, 0, Digest::SHA256.hexdigest('criteria')]], []]],
          [[[[2, 1, 'abc']], []]],
          [[[], [['db', 2, 5, [], 1]]]],
          [[[], [['a' * 129, 2, 1, [], 1]]]],
          [[[], [['db', 2, 1, []]]]],
          [[[], [['db', 2, 1, [], -1]]]],
          [[[], Array.new(301) { ['db', 2, 1, [], 1] }]]
        ]
      end

      with_them do
        it 'rejects it', :aggregate_failures do
          risk_assessment.criteria_data = criteria_data

          expect(risk_assessment).to be_invalid
          expect(risk_assessment.errors[:criteria_data]).to be_present
        end
      end
    end

    describe '#results_data' do
      subject(:risk_assessment) { build_stubbed(:merge_requests_risk_assessment, :completed) }

      it 'accepts a result without a level from the model' do
        risk_assessment.results_data = [[0, nil, 4, '']]

        expect(risk_assessment).to be_valid
      end

      where(:results_data) do
        [
          [[[0, 2, 5, 'reason']]],
          [[[0, 2, nil, 'reason']]],
          [[[0, 2, 3]]],
          [[[0, 2, 3, 1, 'reason']]],
          [[[0, 2, 3, 'a' * 501]]]
        ]
      end

      with_them do
        it 'rejects it', :aggregate_failures do
          risk_assessment.results_data = results_data

          expect(risk_assessment).to be_invalid
          expect(risk_assessment.errors[:results_data]).to be_present
        end
      end

      it 'rejects a result for an area that is not in the criteria', :aggregate_failures do
        risk_assessment.results_data = [[1, 2, 3, 'reason']]

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors[:base])
          .to include(_('Results must refer to each area of the criteria at most once.'))
      end

      it 'rejects two results for one area', :aggregate_failures do
        risk_assessment.results_data = [[0, 2, 3, 'reason'], [0, 1, 3, 'reason']]

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors[:base])
          .to include(_('Results must refer to each area of the criteria at most once.'))
      end

      it 'rejects a reason of more than 500 bytes', :aggregate_failures do
        risk_assessment.results_data = [[0, 2, 3, 'é' * 251]]

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors[:base])
          .to include(format(_('Reasons must be %{limit} bytes or fewer.'), limit: 500))
      end
    end

    describe 'encoded payloads' do
      it 'rejects results larger than the column limit', :aggregate_failures do
        risk_assessment.results = SecureRandom.random_bytes(64.kilobytes + 1)

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors.of_kind?(:results, :too_long)).to be(true)
        expect(risk_assessment.errors.of_kind?(:results, :invalid)).to be(true)
      end

      it 'rejects criteria that are not compressed JSON', :aggregate_failures do
        risk_assessment.criteria = 'not compressed'

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors.of_kind?(:criteria, :invalid)).to be(true)
      end

      it 'rejects criteria that match the schema but decode to more than the limit', :aggregate_failures do
        risk_assessment.criteria_data = [[], Array.new(300) { ['a' * 128, 2, 1, Array.new(4) { 'e' * 255 }, nil] }]

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors.of_kind?(:criteria, :invalid)).to be(true)
        expect(risk_assessment.errors[:criteria_data]).to be_empty
      end

      it 'does not check the results against criteria that cannot be decoded', :aggregate_failures do
        risk_assessment.assign_attributes(criteria: 'not compressed', results_data: [[5, 2, 3, 'reason']])

        expect(risk_assessment).to be_invalid
        expect(risk_assessment.errors[:base]).to be_empty
      end
    end
  end

  describe '#criteria_data=' do
    it 'stores compressed JSON and clears it with nil' do
      risk_assessment.criteria_data = [[], []]

      expect(Gitlab::Duo::RiskAssessment::PayloadCodec.decode(risk_assessment.criteria)).to eq([[], []])

      risk_assessment.criteria_data = nil

      expect(risk_assessment.criteria).to be_nil
      expect(risk_assessment.criteria_data).to be_nil
    end
  end

  describe 'decoded payloads' do
    it 'cannot be changed in place, so validation checks the payload that is saved', :aggregate_failures do
      risk_assessment.results_data = [[0, 2, 3, 'reason']]

      expect { risk_assessment.criteria_data.last << ['other', 2, nil, [], 1] }.to raise_error(FrozenError)
      expect { risk_assessment.results_data << [1, 2, 3, 'reason'] }.to raise_error(FrozenError)
      expect { risk_assessment.results_data.first.last << ' more' }.to raise_error(FrozenError)
    end
  end

  describe '#partition_month' do
    it 'defaults to the first day of the current month', time_travel_to: '2026-12-17 10:00 UTC' do
      expect(described_class.new.partition_month).to eq(Date.new(2026, 12, 1))
    end

    it 'is always the first day of a month' do
      risk_assessment.partition_month = '2026-11-23'

      expect(risk_assessment.partition_month).to eq(Date.new(2026, 11, 1))
    end

    it 'is required', :aggregate_failures do
      risk_assessment.partition_month = nil

      expect(risk_assessment).to be_invalid
      expect(risk_assessment.errors[:partition_month]).to be_present
    end
  end

  describe 'sharding key' do
    let_it_be(:merge_request) { create(:merge_request) }

    subject { build(:merge_requests_risk_assessment, merge_request: merge_request, project_id: nil) }

    it { is_expected.to populate_sharding_key(:project_id).with(merge_request.project_id) }
  end

  describe 'uniqueness of a diff and criteria' do
    let_it_be(:merge_request) { create(:merge_request) }
    let_it_be(:risk_assessment) { create(:merge_requests_risk_assessment, merge_request: merge_request) }

    it 'rejects a second risk assessment in the same month' do
      duplicate = build(:merge_requests_risk_assessment, merge_request: merge_request,
        patch_id_sha: risk_assessment.patch_id_sha)

      expect { duplicate.save! }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'accepts a risk assessment for other criteria' do
      other = build(:merge_requests_risk_assessment, merge_request: merge_request,
        patch_id_sha: risk_assessment.patch_id_sha, criteria_digest: Digest::SHA256.hexdigest('other'))

      expect(other.save).to be(true)
    end

    it 'accepts risk assessments without a patch ID' do
      risk_assessments = build_list(:merge_requests_risk_assessment, 2, merge_request: merge_request, patch_id_sha: nil)

      expect(risk_assessments.map(&:save)).to all(be(true))
    end
  end

  describe 'scopes' do
    let_it_be(:merge_request) { create(:merge_request) }
    let_it_be(:risk_assessment) { create(:merge_requests_risk_assessment, merge_request: merge_request) }
    let_it_be(:other_risk_assessment) { create(:merge_requests_risk_assessment) }

    describe '.for_merge_request' do
      it 'returns the risk assessments of the merge request, by record or by ID', :aggregate_failures do
        expect(described_class.for_merge_request(merge_request)).to match_array([risk_assessment])
        expect(described_class.for_merge_request(merge_request.id)).to match_array([risk_assessment])
      end

      it 'reads only the partitions of the retention period' do
        current_month = Time.current.utc.to_date.beginning_of_month
        risk_assessments = [-6, 1].index_with do |offset|
          create(:merge_requests_risk_assessment, merge_request: merge_request,
            partition_month: current_month + offset.months)
        end

        expect(described_class.for_merge_request(merge_request))
          .to match_array([risk_assessment, risk_assessments[-6]])
      end
    end

    describe '.latest_completed_for_patch_id' do
      it 'returns the completed risk assessment of the patch ID that completed last, not the one created last',
        :aggregate_failures do
        patch_id_sha = Digest::SHA256.hexdigest('patch')
        latest = create(:merge_requests_risk_assessment, :completed, patch_id_sha: patch_id_sha)
        create(:merge_requests_risk_assessment, :completed, patch_id_sha: patch_id_sha, completed_at: 1.day.ago)
        create(:merge_requests_risk_assessment, :failed, patch_id_sha: patch_id_sha)

        expect(described_class.latest_completed_for_patch_id(patch_id_sha)).to eq(latest)
        expect(described_class.latest_completed_for_patch_id(risk_assessment.patch_id_sha)).to be_nil
      end
    end
  end

  describe '.retained_partition_months', time_travel_to: '2026-12-17 10:00 UTC' do
    it 'runs from the month the retention period starts to the current month' do
      expect(described_class.retained_partition_months).to eq(Date.new(2026, 6, 1)..Date.new(2026, 12, 1))
    end
  end

  describe 'loose foreign keys' do
    context 'when the project is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:project) }
        let_it_be(:model) do
          create(:merge_requests_risk_assessment, merge_request: create(:merge_request, source_project: parent))
        end

        let(:lfk_column) { :project_id }
      end
    end

    context 'when the merge request is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:merge_request) }
        let_it_be(:model) { create(:merge_requests_risk_assessment, merge_request: parent) }
      end
    end

    context 'when the workflow is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_nullify do
        let_it_be(:parent) { create(:duo_workflows_workflow) }
        let_it_be(:model) { create(:merge_requests_risk_assessment, duo_workflow: parent) }
      end
    end
  end

  describe 'partition pruning' do
    let(:risk_assessment) { create(:merge_requests_risk_assessment) }

    it 'updates, locks, reloads and deletes a risk assessment by its id and partition_month', :aggregate_failures do
      risk_assessment

      recorder = ActiveRecord::QueryRecorder.new do
        risk_assessment.lock!
        risk_assessment.update!(changed_files_count: 1)
        risk_assessment.reload
        risk_assessment.destroy!
      end

      queries = recorder.log.grep(/\A(SELECT|UPDATE|DELETE) .*"p_merge_requests_risk_assessments"/)

      expect(queries.size).to eq(4)
      expect(queries).to all(include('"partition_month" ='))
    end
  end
end
