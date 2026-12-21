# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::RemediationDismissal, feature_category: :dependency_management do
  let_it_be(:project) { create(:project) }

  describe 'associations' do
    it { is_expected.to belong_to(:remediation).required }
    it { is_expected.to belong_to(:project).required }
    it { is_expected.to belong_to(:merge_request).optional }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:version) }
    it { is_expected.to validate_length_of(:version).is_at_most(255) }
    it { is_expected.to validate_presence_of(:dismissed_at) }
  end

  describe '.for_merge_request' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }
    let_it_be(:remediation) { create(:dependency_management_remediation, :dismissed, project: project) }
    let_it_be(:close) do
      create(:dependency_management_remediation_dismissal, remediation: remediation, merge_request: merge_request)
    end

    let_it_be(:orphaned) do
      create(:dependency_management_remediation_dismissal, remediation: remediation, version: '4.17.20',
        merge_request: nil)
    end

    it 'finds the closes of that merge request' do
      expect(described_class.for_merge_request(merge_request)).to contain_exactly(close)
    end

    # A nil id would otherwise match every close the loose foreign key orphaned.
    it 'finds nothing for a merge request without an id' do
      expect(described_class.for_merge_request(MergeRequest.new)).to be_empty
    end
  end

  it 'is deleted with its remediation' do
    close = create(:dependency_management_remediation_dismissal,
      remediation: create(:dependency_management_remediation, project: project))

    expect { close.remediation.delete }.to change { described_class.exists?(close.id) }.to(false)
  end

  context 'with loose foreign key on dependency_management_remediation_dismissals.project_id' do
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
      let_it_be(:parent) { create(:project) }
      let_it_be(:model) do
        create(:dependency_management_remediation_dismissal,
          remediation: create(:dependency_management_remediation, :dismissed, project: parent))
      end
    end
  end

  context 'with loose foreign key on dependency_management_remediation_dismissals.merge_request_id' do
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_nullify do
      let_it_be(:parent) { create(:merge_request) }
      let_it_be(:model) do
        create(:dependency_management_remediation_dismissal,
          remediation: create(:dependency_management_remediation, :dismissed, project: parent.source_project),
          merge_request: parent)
      end
    end
  end
end
