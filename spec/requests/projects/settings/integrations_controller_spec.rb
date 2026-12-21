# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Settings::IntegrationsController, feature_category: :webhooks do
  let_it_be(:project) { create(:project) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:integration) { create(:datadog_integration, project: project) }
  let_it_be_with_reload(:hook) { integration.service_hook }

  describe 'PUT #delivery_logging' do
    let(:hook_params) { { log_successful_deliveries: '1', log_failed_deliveries: '0' } }
    let(:target_integration) { integration }

    subject(:request) do
      put delivery_logging_project_settings_integration_path(project, target_integration),
        params: { hook: hook_params }
    end

    context 'when the user is a maintainer' do
      before do
        sign_in(maintainer)
      end

      it 'updates the delivery logging settings and redirects to the integration', :aggregate_failures do
        request

        expect(response).to redirect_to(edit_project_settings_integration_path(project, integration))
        expect(flash[:notice]).to eq(s_('Integrations|Delivery logging settings saved.'))
        expect(hook.reload).to have_attributes(log_successful_deliveries: true, log_failed_deliveries: false)
      end

      context 'when other hook attributes are given' do
        let(:hook_params) { super().merge(url: 'https://example.com/other') }

        it 'does not change them' do
          expect { request }.not_to change { hook.reload.url }
        end
      end

      context 'when the update fails' do
        before do
          allow_next_instance_of(WebHooks::UpdateService) do |service|
            allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Invalid url given'))
          end
        end

        it 'redirects with the error', :aggregate_failures do
          request

          expect(response).to redirect_to(edit_project_settings_integration_path(project, integration))
          expect(flash[:alert]).to eq('Invalid url given')
        end
      end

      context 'when the integration has no webhook' do
        let_it_be(:jira_integration) { create(:jira_integration, project: project) }

        let(:target_integration) { jira_integration }

        it 'returns not found' do
          request

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when the integration inherits its settings' do
        let_it_be(:instance_integration) { create(:jenkins_integration, :instance) }
        let_it_be(:inherited_integration) do
          create(:jenkins_integration, project: project, inherit_from_id: instance_integration.id)
        end

        let(:target_integration) { inherited_integration }

        it 'updates the hook and keeps the integration inheriting', :aggregate_failures do
          request

          expect(inherited_integration.service_hook.reload)
            .to have_attributes(log_successful_deliveries: true, log_failed_deliveries: false)
          expect(inherited_integration.reload.inherit_from_id).to eq(instance_integration.id)
        end
      end
    end

    context 'when the user is a developer' do
      before do
        sign_in(developer)
      end

      it 'returns not found and does not change the hook', :aggregate_failures do
        request

        expect(response).to have_gitlab_http_status(:not_found)
        expect(hook.reload).to have_attributes(log_successful_deliveries: false, log_failed_deliveries: true)
      end
    end

    context 'when the user is not signed in' do
      it 'redirects to the sign-in page' do
        request

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
