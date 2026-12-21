# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project > Settings > Packages and registries > Container registry tag expiration policy',
  feature_category: :container_registry do
  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:project) { create(:project, namespace: user.namespace) }

  let(:container_registry_enabled) { true }
  let(:container_registry_enabled_on_project) { ProjectFeature::ENABLED }

  subject(:visit_cleanup_tags_page) do
    visit cleanup_image_tags_project_settings_packages_and_registries_path(project)
  end

  before do
    project.project_feature.update!(container_registry_access_level: container_registry_enabled_on_project)
    project.container_expiration_policy.update!(enabled: true)

    sign_in(user)
    stub_container_registry_config(enabled: container_registry_enabled)
    allow(ContainerRegistry::GitlabApiClient).to receive(:supports_gitlab_api?).and_return(true)
  end

  context 'as owner', :js do
    it 'shows active tab on sidebar' do
      visit_cleanup_tags_page

      within_testid('super-sidebar') do
        expect(page).to have_css('button[aria-expanded="true"]', text: 'Settings')
        expect(page).to have_css('[aria-current="page"]', text: 'Packages and registries')
      end
    end

    it 'shows the breadcrumb' do
      visit_cleanup_tags_page

      expect(find_by_testid('breadcrumb-links')).to have_text('Container registry cleanup policies')
    end

    it 'passes axe automated accessibility testing' do
      visit_cleanup_tags_page

      expect(page).to have_select('Run cleanup')

      expect(page).to be_axe_clean.within_testid('container-expiration-policy-project-settings')
                                  .skipping :'link-in-text-block'
    end
  end

  context 'when registry is disabled' do
    let(:container_registry_enabled) { false }

    it 'does not exists' do
      visit_cleanup_tags_page

      expect(page).to have_gitlab_http_status(:not_found)
    end
  end

  context 'when container registry is disabled on project' do
    let(:container_registry_enabled_on_project) { ProjectFeature::DISABLED }

    it 'does not exists' do
      visit_cleanup_tags_page

      expect(page).to have_gitlab_http_status(:not_found)
    end
  end
end
