# frozen_string_literal: true

require 'spec_helper'

RSpec.describe EE::API::Helpers::ProjectsHelpers, feature_category: :groups_and_projects do
  let_it_be(:project) { create(:project) }

  let(:helper) { Class.new { include ::API::Helpers::ProjectsHelpers }.new }

  describe '#restrict_attrs_for_sec_ai_workflow_setting!' do
    let(:attrs) { { description: 'new description', duo_sast_vr_workflow_enabled: true } }

    subject(:restrict_attrs) { helper.restrict_attrs_for_sec_ai_workflow_setting!(project, attrs) }

    before do
      stub_licensed_features(ai_features: true)
      allow(helper).to receive(:current_user).and_return(user)
    end

    context 'when the user can admin the project' do
      let_it_be(:user) { create(:user, maintainer_of: project) }

      it 'keeps every attribute' do
        restrict_attrs

        expect(attrs).to eq(description: 'new description', duo_sast_vr_workflow_enabled: true)
      end
    end

    context 'when the user can only update security AI workflow settings' do
      let_it_be(:user) { create(:user, security_manager_of: project) }

      it 'keeps only the security AI workflow attributes' do
        restrict_attrs

        expect(attrs).to eq(duo_sast_vr_workflow_enabled: true)
      end
    end

    context 'when the user cannot admin the project or update security AI workflow settings' do
      let_it_be(:user) { create(:user, developer_of: project) }

      it 'leaves the attributes for the endpoint authorization to reject' do
        restrict_attrs

        expect(attrs).to eq(description: 'new description', duo_sast_vr_workflow_enabled: true)
      end
    end
  end
end
