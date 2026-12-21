# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DashboardController, feature_category: :system_access do
  context 'token authentication' do
    context 'for issues atom' do
      let(:user) { create(:user) }
      let(:token) { create(:personal_access_token, user: user) }

      it 'redirects to work items dashboard' do
        get issues_dashboard_url(:atom, assignee_username: user.username),
          params: { private_token: token.token }

        expect(response).to have_gitlab_http_status(:moved_permanently)
      end
    end

    context 'for issues_calendar ics' do
      let(:user) { create(:user) }
      let(:token) { create(:personal_access_token, user: user) }

      it 'redirects to work items dashboard' do
        get issues_dashboard_url(:ics, assignee_username: user.username),
          params: { private_token: token.token }

        expect(response).to have_gitlab_http_status(:moved_permanently)
      end
    end

    it_behaves_like 'authenticates sessionless user for the request spec', 'work_items atom', public_resource: false do
      let(:url) { work_items_dashboard_url(:atom, assignee_username: user.username) }
    end

    it_behaves_like 'authenticates sessionless user for the request spec', 'work_items_calendar ics', public_resource: false do
      let(:url) { work_items_dashboard_url(:ics, assignee_username: user.username) }
    end
  end

  context 'issues dashboard' do
    it_behaves_like 'rate limited endpoint', rate_limit_key: :search_rate_limit do
      let_it_be(:current_user) { create(:user) }

      before do
        sign_in current_user
      end

      def request
        get issues_dashboard_path, params: { scope: 'merge_requests', search: 'test' }
      end

      def request_with_second_scope
        get issues_dashboard_path, params: { scope: 'issues', search: 'test' }
      end
    end
  end

  context 'merge requests dashboard' do
    let_it_be(:current_user) { create(:user) }

    before do
      sign_in current_user
    end

    it_behaves_like 'rate limited endpoint', rate_limit_key: :search_rate_limit do
      def request
        get merge_requests_dashboard_path, params: { scope: 'issues', search: 'test' }
      end

      def request_with_second_scope
        get merge_requests_dashboard_path, params: { scope: 'merge_requests', search: 'test' }
      end
    end

    it 'redirects to search page with the current query string' do
      get merge_requests_dashboard_path, params: { assignee_username: current_user.username }

      expect(response).to redirect_to(merge_requests_search_dashboard_path(params: { assignee_username: current_user.username }))
    end
  end

  context 'search merge requests dashboard' do
    it_behaves_like 'rate limited endpoint', rate_limit_key: :search_rate_limit do
      let_it_be(:current_user) { create(:user) }

      before do
        sign_in current_user
      end

      def request
        get merge_requests_search_dashboard_path, params: { scope: 'merge_requests', search: 'test' }
      end

      def request_with_second_scope
        get merge_requests_search_dashboard_path, params: { scope: 'issues', search: 'test' }
      end
    end

    describe 'rendering' do
      let_it_be(:current_user) { create(:user) }

      before do
        sign_in current_user
      end

      it 'mounts the Vue app without building the finder query' do
        expect(MergeRequestsFinder).not_to receive(:new)

        get merge_requests_search_dashboard_path, params: { assignee_username: current_user.username }

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('js-merge-request-dashboard')
      end

      it 'mounts the Vue app when no filters are set' do
        expect(MergeRequestsFinder).not_to receive(:new)

        get merge_requests_search_dashboard_path

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('js-merge-request-dashboard')
      end
    end
  end

  shared_examples 'load project events' do
    let_it_be(:current_user) { create(:user) }
    let_it_be(:user1) { create(:user) }
    let_it_be(:project) { create(:project, :public) }
    let_it_be(:events) { create_list(:event, 25, author: user1, project: project) } # rubocop:disable FactoryBot/ExcessiveCreateList -- We need more than 20 events to demonstrate how the controller limits the amount of returned objects

    before_all do
      project.add_developer(current_user)
      Projects::ToggleStarService.new(project: project, current_user: current_user).execute
    end

    before do
      sign_in current_user
    end

    shared_examples 'returns the default number of project events' do |params|
      it 'returns the default number of events' do
        get activity_dashboard_path, params: { filter: filter }.merge(params), as: :json

        expect(json_response['count']).to be(20)
      end
    end

    describe 'limit parameter validation' do
      context 'when the limit param is not present' do
        it_behaves_like 'returns the default number of project events', {}
      end

      context 'when the param value is negative' do
        it_behaves_like 'returns the default number of project events', { limit: -1 }
      end

      context 'when the param value is non-numeric' do
        it_behaves_like 'returns the default number of project events', { limit: 'woof' }
      end

      context 'when the param value is zero' do
        it_behaves_like 'returns the default number of project events', { limit: 0 }
      end

      context 'when the param value is a valid positive integer' do
        it 'returns the requested number of events' do
          get activity_dashboard_path, params: { filter: filter, limit: 10 }, as: :json

          expect(json_response['count']).to be(10)
        end
      end
    end

    describe 'offset parameter validation' do
      context 'when the offset param is negative' do
        it_behaves_like 'returns the default number of project events', { offset: -1 }
      end

      context 'when the offset param is non-numeric' do
        it_behaves_like 'returns the default number of project events', { offset: 'woof' }
      end
    end
  end

  context "when fetching user's projects activity" do
    let_it_be(:filter) { 'projects' }

    it_behaves_like 'load project events'
  end

  context "when fetching user's projects activity with 'your_projects' filter" do
    let_it_be(:filter) { 'your_projects' }

    it_behaves_like 'load project events'
  end

  context 'when fetching starred projects activity' do
    let_it_be(:filter) { 'starred' }

    it_behaves_like 'load project events'
  end

  context "when fetching all user activity" do
    let_it_be(:current_user) { create(:user) }
    let_it_be(:recent_project) { create(:project, :public, title: "Recent Project") }
    let_it_be(:old_project) { create(:project, :public, title: "Old Project") }
    let_it_be(:oldest_event) { create(:event, author: current_user, project: old_project, created_at: 2.days.ago.beginning_of_day) }
    let_it_be(:most_recent_event) { create(:event, author: current_user, project: recent_project, created_at: 1.day.ago.beginning_of_day) }

    before do
      sign_in current_user
    end

    describe "limit parameter validation" do
      before do
        stub_const('UserRecentEventsFinder::DEFAULT_LIMIT', 1)
      end

      context "when the limit parameter is not present" do
        it "responds with the default number of events" do
          get activity_dashboard_path, as: :json

          expect(json_response['count']).to be(1)
        end
      end

      context "when the limit param value is negative" do
        it "responds with the default number of events" do
          get activity_dashboard_path, params: { limit: -2 }, as: :json

          expect(json_response['count']).to be(1)
        end
      end

      context "when the limit param value is zero" do
        it "responds with no events" do
          get activity_dashboard_path, params: { limit: 0 }, as: :json

          expect(json_response['count']).to be(0)
        end
      end

      context "when the limit param value is non-numeric" do
        it "responds with no events" do
          get activity_dashboard_path, params: { limit: 'xyz' }, as: :json

          expect(json_response['count']).to be(0)
        end
      end

      context "when the limit parameter value is a valid positive integer" do
        it "responds with the corresponding number of events" do
          get activity_dashboard_path, params: { limit: 2 }, as: :json

          expect(json_response['count']).to be(2)
        end
      end
    end

    shared_examples 'it returns the first page of events' do |params|
      it 'returns the first page of events' do
        get activity_dashboard_path, params: params, as: :json

        expect(json_response['count']).to be(1)
        expect(json_response['html']).to match(/#{recent_project.title}/)
      end
    end

    describe "offset parameter validation" do
      before do
        stub_const('UserRecentEventsFinder::DEFAULT_LIMIT', 1)
      end

      context "when the offset param is not present" do
        it_behaves_like 'it returns the first page of events', {}
      end

      context "when the offset param value is negative" do
        it_behaves_like 'it returns the first page of events', { offset: -2 }
      end

      context "when the offset param value is non-numeric" do
        it_behaves_like 'it returns the first page of events', { offset: 'woof' }
      end

      context "when the offset param value is zero" do
        it_behaves_like 'it returns the first page of events', { offset: 0 }
      end

      context "when the offset param value is a valid positive integer" do
        it "responds with the corresponding page of events" do
          get activity_dashboard_path, params: { offset: 1 }, as: :json

          expect(json_response['count']).to be(1)
          expect(json_response['html']).to match(/#{old_project.title}/)
        end
      end
    end
  end

  describe 'GET activity as JSON with organization isolation' do
    let_it_be_with_reload(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:user) { create(:user, organization: organization) }
    let_it_be(:followed_user) { create(:user, organization: organization) }
    let_it_be(:project) { create(:project, :public, organization: organization, developers: [user, followed_user]) }
    let_it_be(:other_project) do
      create(:project, :public, organization: other_organization, developers: [user, followed_user])
    end

    let(:current_organization) { organization }
    let(:limit) { nil }
    let(:offset) { nil }

    subject(:activity) do
      get activity_dashboard_path, params: { filter: filter, limit: limit, offset: offset }.compact, as: :json

      json_response
    end

    before_all do
      user.follow(followed_user)

      [user, followed_user].each do |author|
        create(:event, :created, project: project, target: create(:issue, project: project), author: author)
        create(:event, :created, project: other_project, target: create(:issue, project: other_project),
          author: author)
      end
    end

    before do
      sign_in(user)
      cookies[:event_filter] = 'all'
    end

    shared_examples 'user activity' do
      context 'when the current organization is isolated' do
        include_context 'with an isolated current organization'

        it 'drops events of other organizations and counts the loaded events', :aggregate_failures do
          expect(activity['count']).to eq(Event.where(author: author).count)
          expect(activity['html']).to include(project.full_path)
          expect(activity['html']).not_to include(other_project.full_path)
        end

        context 'when every event of the first page belongs to another organization' do
          let(:limit) { 1 }

          it 'renders the empty state and counts the loaded event', :aggregate_failures do
            expect(activity['count']).to eq(1)
            expect(activity['html']).to include(_('No activities found'))
            expect(activity['html']).not_to include(other_project.full_path)
          end
        end

        context 'when every event of a later page belongs to another organization' do
          let(:limit) { 1 }
          let(:offset) { 1 }

          before do
            create(:event, :created, project: project, target: create(:issue, project: project), author: author)
          end

          it 'renders an empty page and counts the loaded event so the next page follows it', :aggregate_failures do
            expect(activity['count']).to eq(1)
            expect(activity['html']).to be_empty
          end
        end

        context 'when the next page holds an event of the current organization' do
          let(:limit) { 1 }
          let(:offset) { 1 }

          it 'renders it' do
            expect(activity['html']).to include(project.full_path)
          end
        end
      end

      context 'when the current organization is not isolated' do
        before do
          stub_current_data_context(organization: organization)
        end

        it 'returns events from all organizations', :aggregate_failures do
          expect(activity['count']).to eq(Event.where(author: author).count)
          expect(activity['html']).to include(project.full_path, other_project.full_path)
        end
      end
    end

    shared_examples 'project activity' do
      context 'when the current organization is isolated' do
        include_context 'with an isolated current organization'

        it 'returns only events of projects in the current organization', :aggregate_failures do
          expect(activity['count']).to eq(Event.where(project: project).count)
          expect(activity['html']).to include(project.full_path)
          expect(activity['html']).not_to include(other_project.full_path)
        end

        context 'when the most recent events belong to another organization' do
          let(:limit) { 1 }

          it 'fills the page with events from the current organization', :aggregate_failures do
            expect(activity['count']).to eq(1)
            expect(activity['html']).to include(project.full_path)
          end
        end
      end

      context 'when the current organization is not isolated' do
        before do
          stub_current_data_context(organization: organization)
        end

        it 'returns events of projects in all organizations', :aggregate_failures do
          expect(activity['count']).to eq(Event.where(project: [project, other_project]).count)
          expect(activity['html']).to include(project.full_path, other_project.full_path)
        end
      end
    end

    context 'without filter param' do
      let(:filter) { nil }
      let(:author) { user }

      it_behaves_like 'user activity'
    end

    context 'with "followed" filter' do
      let(:filter) { :followed }
      let(:author) { followed_user }

      it_behaves_like 'user activity'
    end

    %i[projects your_projects starred].each do |project_filter|
      context "with \"#{project_filter}\" filter" do
        let(:filter) { project_filter }

        before_all do
          [project, other_project].each { |starred_project| create(:users_star_project, project: starred_project, user: user) }
        end

        it_behaves_like 'project activity'
      end
    end
  end
end
