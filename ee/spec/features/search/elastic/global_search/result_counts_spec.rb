# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Global elastic search', :elastic, :js, :sidekiq_inline, :disable_rate_limiter,
  feature_category: :global_search do
  let_it_be(:user) { create(:user) }

  let(:project) { create(:project, :repository, :wiki_repo, namespace: user.namespace) }

  before do
    stub_ee_application_setting(elasticsearch_search: true, elasticsearch_indexing: true)

    project.add_maintainer(user)
    sign_in(user)
  end

  describe 'I search globally' do
    before do
      create(:issue, project: project, title: 'project issue')
      ensure_elasticsearch_index!

      visit dashboard_projects_path

      submit_search('project')
    end

    it 'displays a result count only for the active scope' do
      within_testid('search-filter') do
        expect(page).to have_testid('pill-badge', count: 1)
        expect(find_by_testid('nav-item', text: 'Projects')).to have_testid('pill-badge', text: '1')
        expect(find_by_testid('nav-item', text: 'Merge requests')).to have_no_testid('pill-badge')
      end
    end
  end
end
