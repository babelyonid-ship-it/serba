# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'listing forks of a project', feature_category: :source_code_management do
  include ProjectForksHelper
  include ExternalAuthorizationServiceHelpers

  let(:source) { create(:project, :public, :repository) }
  let!(:fork) { fork_project(source, nil, repository: true) }
  let(:user) { create(:user) }

  before do
    source.add_maintainer(user)
    sign_in(user)
  end

  it 'shows the forked project in the list with commit as description', :sidekiq_might_not_need_inline do
    visit project_forks_path(source)

    page.within('li.project-row') do
      expect(page).to have_text(fork.full_name)
      expect(page).to have_css('a.commit-row-message')
    end
  end

  it 'does not show the commit message when an external authorization service is used' do
    enable_external_authorization_service_check

    visit project_forks_path(source)

    page.within('li.project-row') do
      expect(page).to have_text(fork.full_name)
      expect(page).to have_no_css('a.commit-row-message')
    end
  end

  describe 'Fork button' do
    def expect_fork_button(title:, href:)
      visit project_forks_path(source)

      expect(page).to have_link('Fork', title: title, href: href)
    end

    context 'when the user has not forked the project' do
      it 'links to the fork form' do
        expect_fork_button(title: 'Fork project', href: new_project_fork_path(source))
      end
    end

    context 'when the user has forked the project' do
      let!(:user_fork) { fork_project(source, user, namespace: user.namespace) }

      it 'links to the existing fork' do
        expect_fork_button(title: 'Go to your fork', href: project_path(user_fork))
      end

      context 'when the user also has a group they can create projects in' do
        before do
          create(:group, owners: user)
        end

        it 'links to the fork form' do
          expect_fork_button(title: 'Fork project', href: new_project_fork_path(source))
        end
      end
    end
  end
end
