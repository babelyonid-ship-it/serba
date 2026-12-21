# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::ToggleStarService, feature_category: :groups_and_projects do
  describe '#execute' do
    let_it_be(:project) { create(:project, :public) }
    let_it_be_with_reload(:user) { create(:user) }

    subject(:execute) { described_class.new(project: project, current_user: user).execute }

    context 'when project is not maintaining elasticsearch' do
      before do
        stub_ee_application_setting(elasticsearch_indexing: false)
      end

      it 'does not call Elastic::ProcessBookkeepingService' do
        expect(::Elastic::ProcessBookkeepingService).not_to receive(:track!)
        execute
      end
    end

    context 'when project is maintaining elasticsearch' do
      before do
        stub_ee_application_setting(elasticsearch_indexing: true)
      end

      it 'calls Elastic::ProcessBookkeepingService' do
        expect(::Elastic::ProcessBookkeepingService).to receive(:track!).with(project).once
        execute
      end
    end

    context 'when the user cannot read the project' do
      let_it_be(:project) { create(:project, :private) }

      before do
        stub_ee_application_setting(elasticsearch_indexing: true)
      end

      it 'does not call Elastic::ProcessBookkeepingService' do
        expect(::Elastic::ProcessBookkeepingService).not_to receive(:track!)
        execute
      end
    end

    context 'when user is inactive' do
      before do
        stub_ee_application_setting(elasticsearch_indexing: true)
        user.block
      end

      it 'does not call Elastic::ProcessBookkeepingService' do
        expect(::Elastic::ProcessBookkeepingService).not_to receive(:track!)
        execute
      end
    end
  end
end
