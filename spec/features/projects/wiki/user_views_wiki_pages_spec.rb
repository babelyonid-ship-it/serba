# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project wiki > User views wiki pages', feature_category: :wiki do
  include WikiHelpers

  let_it_be(:user) { create(:user) }

  let(:wiki) { create(:project_wiki, user: user, project: project) }
  let(:project) { create(:project, namespace: user.namespace, creator: user) }

  let!(:wiki_page1) do
    create(:wiki_page, wiki: wiki, title: '3 home', content: '3')
  end

  let!(:wiki_page2) do
    create(:wiki_page, wiki: wiki, title: '1 home', content: '1')
  end

  let!(:wiki_page3) do
    create(:wiki_page, wiki: wiki, title: '2 home', content: '2')
  end

  let(:pages) do
    page.find('.wiki-pages-list').all('li').map { |li| li.find('a') }
  end

  before do
    sign_in(user)
  end

  context 'with the Vue pages list', :js do
    let(:page_titles) { ['1 home', '2 home', '3 home'] }
    let(:extra_records) { nil }

    def listed_page_titles
      within_testid('wiki-pages-list') do
        expect(page).to have_testid('wiki-page-link', count: page_titles.size)

        all_by_testid('wiki-page-link').map(&:text)
      end
    end

    before do
      extra_records
      visit(wiki_path(wiki, action: :pages))
    end

    it 'shows the heading and a link to create a new page' do
      expect(page).to have_testid('page-heading', text: 'Wiki pages')
      expect(page).to have_link('New page')
    end

    it 'lists the pages in ascending order' do
      expect(listed_page_titles).to eq(page_titles)
    end

    it 'links each page to the page' do
      within_testid('wiki-pages-list') do
        expect(page).to have_link('1 home', href: wiki_page_path(wiki, wiki_page2))
      end
    end

    it 'links each page to its edit page' do
      within_testid('wiki-pages-list') do
        expect(page).to have_link('Edit 1 home', href: wiki_page_path(wiki, wiki_page2, action: :edit))
      end
    end

    it 'shows who last edited each page' do
      within_testid('wiki-pages-list') do
        expect(page).to have_testid('wiki-page-last-edited-by', text: 'Last edited by', count: page_titles.size)
      end
    end

    context 'with a page in a directory' do
      let(:extra_records) { create(:wiki_page, wiki: wiki, title: 'docs/setup', content: 'setup') }

      it 'shows the page nested under its folder' do
        within_testid('wiki-directory-content') do
          expect(page).to have_testid('wiki-dir-title', text: 'docs')
          expect(page).to have_link('setup', href: wiki_page_path(wiki, 'docs/setup'))
        end
      end
    end

    context 'with comments on a page' do
      let(:extra_records) do
        create_list(:note_on_wiki_page, 2, noteable: wiki_page2.find_or_create_meta, project: project)
      end

      it 'shows the number of comments' do
        within_testid('wiki-pages-list') do
          expect(page).to have_testid('wiki-page-comments', text: '2', count: 1)
        end
      end
    end

    context 'when the sort direction is reversed' do
      before do
        find_by_testid('wiki-pages-sort-button').click
      end

      it 'lists the pages in descending order without reloading the page' do
        expect(page).to have_current_path(wiki_path(wiki, action: :pages, direction: 'desc'))
        within_testid('wiki-pages-list') do
          expect(page).to have_text(/#{page_titles.reverse.join('.*')}/m)
        end
        expect(listed_page_titles).to eq(page_titles.reverse)
      end
    end
  end

  context 'when wiki_vue_pages is disabled' do
    before do
      stub_feature_flags(wiki_vue_pages: false)
    end

    it 'shows a link to create a new page' do
      visit(wiki_path(wiki, action: :pages))

      expect(page).to have_link('New page')
    end

    context 'when ordered by title' do
      let(:pages_ordered_by_title) { [wiki_page2, wiki_page3, wiki_page1] }

      before do
        visit(wiki_path(wiki, action: :pages))
      end

      context 'when ascending' do
        it 'pages are displayed in direct order' do
          pages.each.with_index do |page_title, index|
            expect(page_title.text).to eq(pages_ordered_by_title[index].title)
          end
        end
      end

      context 'when descending' do
        before do
          page.within('.wiki-sort-dropdown') do
            page.find('.rspec-reverse-sort').click
          end
        end

        it 'pages are displayed in reversed order' do
          pages.reverse_each.with_index do |page_title, index|
            expect(page_title.text).to eq(pages_ordered_by_title[index].title)
          end
        end
      end
    end

    context 'when listing more pages than allowed items per page' do
      let(:items_per_page) { 1 }

      before do
        allow(Kaminari.config).to receive(:default_per_page).and_return(items_per_page)

        visit(wiki_path(wiki, action: :pages))
      end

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

  it_behaves_like 'Wiki redirection'
end
