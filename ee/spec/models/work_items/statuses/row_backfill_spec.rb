# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::Statuses::RowBackfill, feature_category: :team_planning do
  let_it_be(:group) { create(:group) }

  describe '.backfilled_type_ids' do
    let_it_be(:project) { create(:project, group: group) }
    let_it_be(:issue) { create(:work_item, :issue, project: project) }
    let_it_be(:test_case) { create(:work_item, :test_case, project: project) }

    subject(:type_ids) { described_class.backfilled_type_ids(group) }

    it 'includes the stored type id of backfilled types only', :aggregate_failures do
      expect(type_ids).to include(issue.work_item_type_id)
      expect(type_ids).not_to include(test_case.work_item_type_id)
    end

    context 'when the group renamed the Issue type' do
      before do
        stub_saas_features(namespace_scoped_work_item_types: true)
        create(:work_item_custom_type, :converted_from_issue, name: 'Feature', namespace: group)
      end

      it 'still includes the stored type id of its items' do
        expect(type_ids).to include(issue.work_item_type_id)
      end
    end
  end

  describe '.enabled_for?' do
    it 'checks the flag against the root namespace when given a subgroup', :aggregate_failures do
      subgroup = create(:group, parent: group)
      stub_feature_flags(work_item_status_single_column_filter: group)

      expect(described_class.enabled_for?(subgroup)).to be(true)
      expect(described_class.enabled_for?(create(:group))).to be(false)
    end

    it 'is false without a namespace' do
      expect(described_class.enabled_for?(nil)).to be(false)
    end
  end
end
