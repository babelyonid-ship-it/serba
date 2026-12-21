# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::GitlabDuo::MentionEligibility, feature_category: :duo_agent_platform do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:issue) { create(:issue, project: project, author: developer) }

  describe '.supported_item?' do
    it 'supports project issues and tasks', :aggregate_failures do
      expect(described_class.supported_item?(issue)).to be(true)
      expect(described_class.supported_item?(create(:issue, :task, project: project))).to be(true)
    end

    it 'does not support incidents or group-level items', :aggregate_failures do
      expect(described_class.supported_item?(create(:incident, project: project))).to be(false)
      expect(described_class.supported_item?(create(:work_item, :group_level, namespace: group))).to be(false)
    end
  end
end
