# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Contributions Calendar', :js, feature_category: :user_profile do
  include MobileHelpers

  let(:user) { create(:user) }
  let(:contributed_project) { create(:project, :public, :repository) }
  let(:issue_note) { create(:note, project: contributed_project) }

  # Ex/ Sunday, January 1, 2016
  date_format = '%A, %B %-d, %Y'

  issue_title = 'Bug in old browser'
  issue_params = { title: issue_title }

  def get_cell_level_selector(contributions)
    # We currently don't actually test the cases with contributions >= 20
    activity_level_index =
      case contributions
      when 1..9 then 1
      when 10..19 then 2
      when 20..29 then 3
      when 30.. then 4
      else 0
      end

    "button[data-testid='user-contrib-cell'].user-contribution-graph-cell-#{activity_level_index}"
  end

  def get_cell_date_selector(contributions, date)
    contribution_text =
      case contributions
      when 0 then 'No contributions'
      else "#{contributions} #{'contribution'.pluralize(contributions)}"
      end

    "#{get_cell_level_selector(contributions)}[aria-label='#{contribution_text} on #{date}']"
  end

  def get_days_of_week
    (0..6).map do |day_index|
      find("#calendar-cell-1-#{day_index}")['aria-label'][/(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)/]
    end
  end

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

  def note_comment_contribution
    note_comment_params = {
      project: contributed_project,
      action: :commented,
      target: issue_note,
      author_id: user.id
    }

    Event.create!(note_comment_params)
  end

  def calendar_activities
    find_by_testid('calendar-activities')
  end

  shared_context 'when user page is visited' do
    before do
      visit user.username
      wait_for_requests
    end
  end

  before do
    sign_in user
  end

  describe 'calendar day selection' do
    let(:today) { Date.current.strftime(date_format) }

    before do
      push_code_contribution
    end

    include_context 'when user page is visited'

    it 'displays calendar' do
      expect(page).to have_css('[data-testid="contrib-calendar"]')
    end

    it 'displays recent activities' do
      expect(calendar_activities).to have_text('1 Contribution in the last 12 months')
    end

    describe 'select calendar day' do
      before do
        find(get_cell_date_selector(1, today)).click
        wait_for_requests
      end

      it 'displays calendar day activities' do
        expect(calendar_activities).to have_text("1 Contribution for #{today}")
        expect(calendar_activities).to have_css('[data-testid="contribution-event"]', count: 1)
      end

      describe 'select another calendar day' do
        let(:four_weeks_ago) { 4.weeks.ago.to_date.strftime(date_format) }

        before do
          find(get_cell_date_selector(0, four_weeks_ago)).click
        end

        it 'displays different calendar day activities' do
          expect(calendar_activities).to have_text("0 Contributions for #{four_weeks_ago}")
          expect(calendar_activities).to have_text('No contributions were found.')
        end
      end

      describe 'deselect calendar day' do
        before do
          find(get_cell_date_selector(1, today)).click
        end

        it 'displays recent activities' do
          expect(calendar_activities).to have_text('1 Contribution in the last 12 months')
        end
      end
    end
  end

  describe 'calendar daily activities' do
    shared_examples 'a day with activity' do |contribution_count:|
      include_context 'when user page is visited'

      it 'displays calendar activity square for 1 contribution', :sidekiq_inline do
        expect(page).to have_selector(get_cell_level_selector(contribution_count), count: 1)

        today = Date.current.strftime(date_format)
        expect(page).to have_selector(get_cell_date_selector(contribution_count, today), count: 1)
      end
    end

    describe '1 issue and 1 work item creation calendar activity' do
      before do
        Issues::CreateService.new(
          container: contributed_project,
          current_user: user,
          params: issue_params
        ).execute
        WorkItems::CreateService.new(
          container: contributed_project,
          current_user: user,
          params: { title: 'new task' }
        ).execute
      end

      it_behaves_like 'a day with activity', contribution_count: 2

      describe 'issues are shown in the activity log' do
        include_context 'when user page is visited'

        it 'displays calendar activity log', :sidekiq_inline do
          expect(calendar_activities).to have_css('[data-testid="contribution-event"]', text: 'Opened issue', count: 2)
        end
      end
    end

    describe '1 comment calendar activity' do
      before do
        note_comment_contribution
      end

      it_behaves_like 'a day with activity', contribution_count: 1
    end

    describe '10 calendar activities' do
      before do
        10.times { push_code_contribution }
      end

      it_behaves_like 'a day with activity', contribution_count: 10
    end

    describe 'calendar activity on two days' do
      before do
        push_code_contribution

        travel_to(Date.yesterday) do
          Issues::CreateService.new(
            container: contributed_project,
            current_user: user,
            params: issue_params
          ).execute
        end
      end

      include_context 'when user page is visited'

      it 'displays calendar activity squares for both days', :sidekiq_inline do
        expect(page).to have_selector(get_cell_level_selector(1), count: 2)
      end

      it 'displays calendar activity square for yesterday', :sidekiq_inline do
        yesterday = Date.yesterday.strftime(date_format)
        expect(page).to have_selector(get_cell_date_selector(1, yesterday), count: 1)
      end

      it 'displays calendar activity square for today' do
        today = Date.current.strftime(date_format)
        expect(page).to have_selector(get_cell_date_selector(1, today), count: 1)
      end
    end
  end

  describe 'first_day_of_week setting' do
    context 'when first day of the week is set to Monday' do
      before do
        stub_application_setting(first_day_of_week: 1)
      end

      include_context 'when user page is visited'

      it 'shows calendar with Monday as the first day of the week' do
        expect(get_days_of_week).to eq(%w[Monday Tuesday Wednesday Thursday Friday Saturday Sunday])
      end
    end

    context 'when first day of the week is set to Sunday' do
      before do
        stub_application_setting(first_day_of_week: 0)
      end

      include_context 'when user page is visited'

      it 'shows calendar with Sunday as the first day of the week' do
        expect(get_days_of_week).to eq(%w[Sunday Monday Tuesday Wednesday Thursday Friday Saturday])
      end
    end
  end
end
