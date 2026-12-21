# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::ConvertService, feature_category: :team_planning do
  let_it_be(:group) { create(:group) }
  let_it_be(:reporter) { create(:user, reporter_of: group) }

  let(:work_item) { create(:work_item, :epic, namespace: group) }
  let(:work_item_type) { ::WorkItems::TypesFramework::Provider.new(group).find_by_base_type(:epic) }

  before do
    stub_licensed_features(epics: true)
  end

  it 'updates a group work item in the group' do
    expect(WorkItems::UpdateService).to receive(:new).with(hash_including(container: group)).and_call_original

    result = described_class.new(work_item, current_user: reporter, work_item_type: work_item_type).execute

    expect(result).to be_success
  end
end
