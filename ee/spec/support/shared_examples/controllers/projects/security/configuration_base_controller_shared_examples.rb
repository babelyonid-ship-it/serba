# frozen_string_literal: true

RSpec.shared_examples Projects::Security::ConfigurationBaseController do
  include ApiHelpers

  let(:security_configuration_user) { create(:user) }

  before do
    sign_in(security_configuration_user)
  end

  describe 'access for all actions' do
    context 'when security dashboard feature is disabled' do
      it 'returns 404' do
        stub_licensed_features(security_dashboard: false)
        project.add_developer(security_configuration_user)

        security_configuration_action

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when security dashboard feature is enabled' do
      before do
        stub_licensed_features(security_dashboard: true)
      end

      context 'when user has guest access' do
        it 'denies access' do
          project.add_guest(security_configuration_user)

          security_configuration_action

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when user has developer access' do
        it 'grants access' do
          project.add_developer(security_configuration_user)

          security_configuration_action

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end
end
