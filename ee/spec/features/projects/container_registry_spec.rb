# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Container Registry', :js, feature_category: :container_registry do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, developers: user) }

  before_all do
    create(:container_repository, name: 'my/image')
    create(:container_repository, name: '')
  end

  before do
    sign_in(user)

    stub_container_registry_info
    stub_container_registry_tags(repository: :any, tags: [])
    allow(ContainerRegistry::GitlabApiClient).to receive(:supports_gitlab_api?).and_return(true)
  end

  context 'when container registry config disabled' do
    before do
      stub_container_registry_config(enabled: false)
    end

    it 'does not have container scanning for registry metadata' do
      visit_container_registry

      expect(page).to have_text(s_('404|404: Page not found'))
      expect(page).to have_no_text s_('ContainerRegistry|Container scanning for registry: Off')
    end
  end

  def visit_container_registry
    visit project_container_registry_index_path(project)
  end
end
