# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group wiki > User views wiki templates', :js, feature_category: :wiki do
  include WikiHelpers

  let_it_be(:user) { create(:user) }

  let(:group) { create(:group) }
  let(:wiki) { create(:group_wiki, user: user, group: group) }

  let!(:wiki_template1) do
    create(:wiki_page, wiki: wiki, title: 'templates/template 3', content: '3')
  end

  let!(:wiki_template2) do
    create(:wiki_page, wiki: wiki, title: 'templates/template 1', content: '1')
  end

  let!(:wiki_template3) do
    create(:wiki_page, wiki: wiki, title: 'templates/template 2', content: '2')
  end

  let(:templates_li) do
    page.find('.wiki-pages-list').all('li')
  end

  let(:templates) do
    templates_li.map { |li| find_by_testid('wiki-page-link', context: li) }
  end

  before do
    stub_group_wikis(true)
    wiki.container.add_owner(user)
    sign_in(user)
  end

  context 'with the Vue templates list' do
    let(:template_titles) { ['template 1', 'template 2', 'template 3'] }

    def listed_template_titles
      within_testid('wiki-pages-list') do
        expect(page).to have_testid('wiki-page-link', count: template_titles.size)

        all_by_testid('wiki-page-link').map(&:text)
      end
    end

    before do
      visit(wiki_path(wiki, action: :templates))
    end

    it 'shows the heading, the card and the more actions dropdown once' do
      expect(page).to have_testid('page-heading', text: 'Wiki templates')
      expect(page).to have_testid('crud-title', text: 'Templates')
      expect(page).to have_testid('crud-count', text: '3')
      expect(page).to have_testid('wiki-more-dropdown', count: 1)
    end

    it 'shows a link to create a new template' do
      within_testid('crud-actions') do
        expect(page).to have_link('New template')
      end
    end

    it 'lists the templates in ascending order' do
      expect(listed_template_titles).to eq(template_titles)
    end

    it 'shows an edit and a create from template button for each template' do
      within_testid('wiki-pages-list') do
        expect(page).to have_link(title: 'Edit template', count: 3)
        expect(page).to have_link('Create from template', count: 3)
        expect(page).to have_link(title: 'Edit template', href: wiki_page_path(wiki, wiki_template2, action: :edit))
      end
    end

    context 'when the sort direction is reversed' do
      before do
        find_by_testid('wiki-templates-sort-button').click
      end

      it 'lists the templates in descending order' do
        expect(page).to have_current_path(wiki_path(wiki, action: :templates, direction: 'desc'))
        expect(listed_template_titles).to eq(template_titles.reverse)
      end
    end

    context 'when there are no templates' do
      let!(:wiki_template1) { nil }
      let!(:wiki_template2) { nil }
      let!(:wiki_template3) { nil }

      it 'shows the empty state' do
        expect(page).to have_testid('wiki-templates-empty', text: 'No templates found')
      end
    end
  end

  context 'when wiki_vue_pages is disabled' do
    let(:items_per_page) { Kaminari.config.default_per_page }

    before do
      stub_feature_flags(wiki_vue_pages: false)
      allow(Kaminari.config).to receive(:default_per_page).and_return(items_per_page)
      visit(wiki_path(wiki, action: :templates))
    end

    it 'shows a link to create a new template' do
      expect(page).to have_link('New template')
    end

    it 'shows an edit button to each template listed' do
      expect(templates_li).to all have_link(title: 'Edit template')
    end

    it 'mounts the more actions dropdown once' do
      expect(page).to have_testid('wiki-more-dropdown', count: 1)
    end

    context 'when ordered by title' do
      let(:pages_ordered_by_title) { [wiki_template2, wiki_template3, wiki_template1] }

      context 'when asc' do
        it 'templates are displayed in direct order' do
          templates.each.with_index do |page_title, index|
            expect(page_title.text).to eq(pages_ordered_by_title[index].title)
          end
        end
      end

      context 'when desc' do
        before do
          page.within('.wiki-sort-dropdown') do
            page.find('.rspec-reverse-sort').click
          end
        end

        it 'templates are displayed in reversed order' do
          templates.reverse_each.with_index do |page_title, index|
            expect(page_title.text).to eq(pages_ordered_by_title[index].title)
          end
        end
      end
    end

    context 'when listing more templates than allowed items per page' do
      let(:items_per_page) { 1 }

      it 'shows pagination controls' do
        page.within('.gl-pagination') do
          expect(page).to have_testid('kaminari-pagination-prev')
          expect(page).to have_link("1")
          expect(page).to have_link("2")
          expect(page).to have_link("3")
          expect(page).to have_testid('kaminari-pagination-next')
        end
      end
    end
  end
end
