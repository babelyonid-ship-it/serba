# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/wikis/_sidebar.html.haml', feature_category: :wiki do
  let(:project) { build_stubbed(:project) }
  let(:wiki) { Wiki.for_container(project, project.first_owner) }

  before do
    assign(:wiki, wiki)
    assign(:project, project)
  end

  context 'when the sidebar comes from a custom page' do
    before do
      sidebar_page = instance_double(WikiPage, path: 'sidebar.md', slug: 'sidebar', content: 'Some sidebar content', wiki: wiki)
      assign(:sidebar_page, sidebar_page)
    end

    it 'does not show an alert' do
      render

      expect(rendered).not_to include('The sidebar failed to load')
      expect(rendered).to have_no_css('.gl-alert.gl-alert-info')
    end

    it 'renders the wiki content' do
      render

      expect(rendered).to include('Some sidebar content')
    end
  end
end
