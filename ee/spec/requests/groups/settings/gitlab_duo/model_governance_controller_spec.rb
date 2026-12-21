# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::Settings::GitlabDuo::ModelGovernanceController, feature_category: :ai_abstraction_layer do
  let_it_be(:group) { create(:group, path: 'acme') }
  let_it_be(:sub_group) { create(:group, parent: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }

  let(:group_param) { group }
  let(:page) { Nokogiri::HTML(response.body) }

  subject(:get_index) { get group_settings_gitlab_duo_model_governance_index_path(group_param) }

  before do
    stub_saas_features(gitlab_com_subscriptions: true)
    stub_licensed_features(code_suggestions: true)
    create(:gitlab_subscription_add_on_purchase, quantity: 50, namespace: group,
      add_on: create(:gitlab_subscription_add_on))
    sign_in(owner)
  end

  shared_examples 'returns not found' do
    it 'renders 404' do
      get_index

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  describe 'GET index' do
    it 'renders the mount element with the view model of the group' do
      get_index

      expect(response).to have_gitlab_http_status(:ok)
      mount = page.at_css('#js-model-governance')
      expect(mount['data-full-path']).to eq('acme')
      expect(page.title).to start_with('Model governance')
    end

    context 'when the user is a maintainer' do
      before do
        sign_in(maintainer)
      end

      it_behaves_like 'returns not found'
    end

    context 'when the group is a subgroup' do
      let(:group_param) { sub_group }

      it_behaves_like 'returns not found'
    end

    context 'when the model_boundary flag is off' do
      before do
        stub_feature_flags(model_boundary: false)
      end

      it_behaves_like 'returns not found'
    end

    context 'when the group cannot open GitLab Duo settings' do
      before do
        stub_licensed_features(code_suggestions: false)
      end

      it_behaves_like 'returns not found'

      it 'refuses the GitLab Duo settings page too' do
        get group_settings_gitlab_duo_path(group)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the instance is not GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it_behaves_like 'returns not found'
    end
  end
end
