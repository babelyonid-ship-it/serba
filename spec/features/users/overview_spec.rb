# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Overview tab on a user profile', :js, feature_category: :user_profile do
  let(:user) { create(:user) }
  let(:contributed_project) { create(:project, :public, :repository) }

  def push_code_contribution
    event = create(:push_event, project: contributed_project, author: user)

    create(
      :push_event_payload,
      event: event,
      commit_from: '11f9ac0a48b62cef25eedede4c1819964f08d5ce',
      commit_to: '1cf19a015df3523caf0a1f9d40c98a267d6a2fc2',
      commit_count: 3,
      ref: 'master'
    )
  end

  before do
    sign_in user
  end

  shared_context 'visit overview tab' do
    before do
      visit user.username
      click_nav user.name
    end
  end

  describe 'activities section' do
    describe 'user has no activities' do
      include_context 'visit overview tab'

      it 'does not show any entries in the list of activities' do
        within_testid('activity-empty-state') do
          expect(page).to have_content('Join or create a group to start contributing by commenting on issues or submitting merge requests!')
        end
        expect(page).to have_no_testid('contribution-event')
      end

      it 'does not show a link to the activity list' do
        expect(page).to have_css('[data-testid="view-all"]', visible: :hidden)
      end
    end

    describe 'user has 3 activities' do
      before do
        3.times { push_code_contribution }
      end

      include_context 'visit overview tab'

      it 'display 3 entries in the list of activities' do
        expect(find_by_testid('calendar-activities')).to have_css('[data-testid="contribution-event"]', count: 3)
      end
    end

    describe 'user has 15 activities' do
      before do
        16.times { push_code_contribution }
      end

      include_context 'visit overview tab'

      it 'displays 15 entries in the list of activities' do
        expect(find_by_testid('calendar-activities')).to have_css('[data-testid="contribution-event"]', count: 15)
      end

      it 'shows a link to the activity list' do
        expect(page).to have_css('[data-testid="view-all"]', visible: :visible)
      end

      it 'links to the activity tab' do
        find_by_testid('view-all').click

        expect(page).to have_current_path("/users/#{user.username}/activity", ignore_query: true)
      end
    end
  end

  describe 'projects section' do
    describe 'user has a personal project' do
      before do
        create(:project, :private, namespace: user.namespace, creator: user) { |p| p.add_maintainer(user) }
      end

      include_context 'visit overview tab'

      it 'shows one entry in the list of projects' do
        page.within('.projects-block') do
          expect(page).to have_css('.gl-card', count: 1)
        end
      end

      it 'shows a link to the project list' do
        expect(find('#js-legacy-tabs-container .projects-block')).to have_css('.js-view-all', visible: :visible)
      end

      it 'shows projects in "card mode"' do
        page.within('#js-legacy-tabs-container .projects-block') do
          expect(find('.js-projects-list-holder')).to have_css('.gl-card')
        end
      end
    end

    describe 'user has more personal projects than the overview shows' do
      before do
        create_list(:project, 4, :private, namespace: user.namespace, creator: user) do |project|
          project.add_maintainer(user)
        end
      end

      include_context 'visit overview tab'

      it 'shows max. 3 entries in the list of projects' do
        page.within('.projects-block') do
          expect(page).to have_css('.gl-card', count: 3)
        end
      end

      it 'shows a link to the project list' do
        expect(find('#js-legacy-tabs-container .projects-block')).to have_css('.js-view-all', visible: :visible)
      end

      it 'does not show pagination' do
        page.within('.projects-block') do
          expect(page).to have_no_css('.gl-pagination')
        end
      end
    end
  end

  describe 'followers section' do
    describe 'user has no followers' do
      before do
        visit user.username
        click_nav 'Followers'
      end

      it 'shows an empty followers list with an info message' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content('You do not have any followers')
          expect(page).to have_no_css('.gl-card')
          expect(page).to have_no_css('.gl-pagination')
        end
      end
    end

    describe 'followers list without pagination' do
      let(:follower) { create(:user) }

      before do
        follower.follow(user)
        visit user.username
        click_nav 'Followers'
      end

      it 'shows followers' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content(follower.name)
          expect(page).to have_css('.gl-card')
          expect(page).to have_no_css('.gl-pagination')
        end
      end
    end

    describe 'followers list with pagination' do
      let(:other_users) { create_list(:user, 2) }

      before do
        stub_const("UsersController::FOLLOWERS_FOLLOWING_USERS_PER_PAGE", 1)

        other_users.each do |follower|
          follower.follow(user)
        end

        visit user.username
        click_nav 'Followers'
      end

      it 'shows paginated followers' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content(other_users.first.name)
          expect(page).to have_css('.gl-card')
          expect(page).to have_css('.gl-pagination')
          expect(page).to have_css('.gl-pagination .js-pagination-page', count: 2)
        end
      end
    end
  end

  describe 'following section' do
    describe 'user is not following others' do
      before do
        visit user.username
        click_nav 'Following'
      end

      it 'shows an empty following list with an info message' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content('You are not following other users')
          expect(page).to have_no_css('.gl-card')
          expect(page).to have_no_css('.gl-pagination')
        end
      end
    end

    describe 'following list without pagination' do
      let(:followee) { create(:user) }

      before do
        user.follow(followee)
        visit user.username
        click_nav 'Following'
      end

      it 'shows following user' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content(followee.name)
          expect(page).to have_css('.gl-card')
          expect(page).to have_no_css('.gl-pagination')
        end
      end
    end

    describe 'following list with pagination' do
      let(:other_users) { create_list(:user, 2) }

      before do
        stub_const("UsersController::FOLLOWERS_FOLLOWING_USERS_PER_PAGE", 1)

        other_users.each do |followee|
          user.follow(followee)
        end

        visit user.username
        click_nav 'Following'
      end

      it 'shows paginated following' do
        page.within('#js-legacy-tabs-container') do
          expect(page).to have_content(other_users.first.name)
          expect(page).to have_css('.gl-card')
          expect(page).to have_css('.gl-pagination')
          expect(page).to have_css('.gl-pagination .js-pagination-page', count: 2)
        end
      end
    end
  end

  describe 'bot user' do
    let(:bot_user) { create(:user, user_type: :security_bot) }

    shared_context "visit bot's overview tab" do
      before do
        visit bot_user.username
        click_nav bot_user.name
      end
    end

    include_context "visit bot's overview tab"

    it "activity panel's title is 'Activity'" do
      expect(find('#js-legacy-tabs-container')).to have_css('h2', text: 'Activity')
    end

    it 'does not show projects panel' do
      expect(page).to have_no_css('.projects-block')
    end
  end

  private

  def click_nav(title)
    within_testid('super-sidebar') do
      click_link title
    end
    wait_for_requests
  end
end
