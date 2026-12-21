# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Analytics::IssuesAnalyticsController, :clean_gitlab_redis_rate_limiting, feature_category: :devops_reports do
  let_it_be(:project) { create(:project, :public) }
  let_it_be(:other_project) { create(:project, :public) }

  def get_chart_data(project: self.project, ip: '1.2.3.4')
    get project_analytics_issues_analytics_path(project, format: :json), env: { 'REMOTE_ADDR' => ip }
  end

  before do
    stub_licensed_features(issues_analytics: true)
    stub_application_setting(issues_analytics_limit: 1)
  end

  context 'when an anonymous user requests the chart data of a public project' do
    it 'returns 429 after the limit' do
      get_chart_data
      expect(response).to have_gitlab_http_status(:ok)

      get_chart_data
      expect(response).to have_gitlab_http_status(:too_many_requests)
    end

    it 'counts each IP address separately' do
      get_chart_data
      get_chart_data(ip: '5.6.7.8')

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'counts each project separately' do
      get_chart_data
      get_chart_data(project: other_project)

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  context 'when a signed-in user requests from an IP address that anonymous users have rate limited' do
    it 'counts the user separately' do
      get_chart_data

      login_as(create(:user))
      get_chart_data

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  context 'when issues_analytics_limit is 0' do
    before do
      stub_application_setting(issues_analytics_limit: 0)
    end

    it 'does not rate limit' do
      2.times { get_chart_data }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /:namespace/:project/-/analytics/issues_analytics' do
    let_it_be(:user) { create(:user) }
    let_it_be(:group) { create(:group, owners: user) }
    let_it_be(:analytics_project) { create(:project, :empty_repo, namespace: group) }
    let_it_be(:confidential_issue) { create(:issue, project: analytics_project, confidential: true) }
    let_it_be(:closed_issue) { create(:issue, :closed, project: analytics_project) }

    let(:path) { project_analytics_issues_analytics_path(analytics_project) }

    context 'when issue analytics is not available for license' do
      before do
        stub_licensed_features(issues_analytics: false)
        login_as(user)
      end

      it 'returns 404' do
        get path

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when user does not have permission to read the resource' do
      before do
        login_as(create(:user))
      end

      it 'returns 404' do
        get path

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when issue analytics is available for license' do
      before do
        login_as(user)
      end

      context 'as HTML' do
        it 'renders the show page' do
          get path, params: { months_back: 2 }

          expect(response.body).to have_css('#js-issues-analytics')
        end

        it 'does not apply the rate limit', :aggregate_failures do
          2.times { get path, params: { months_back: 2 } }

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css('#js-issues-analytics')
        end
      end

      context 'as JSON' do
        let(:expected_date) { confidential_issue.created_at.strftime(IssuablesAnalytics::DATE_FORMAT) }

        it 'renders chart data as JSON' do
          get path, params: { format: :json }

          expect(json_response).to include(expected_date => 2)
        end

        context 'when user cannot view issues' do
          let_it_be(:guest) { create(:user) }

          before_all do
            group.add_guest(guest)
          end

          before do
            login_as(guest)
          end

          it 'does not count issues which user cannot view' do
            get path, params: { format: :json }

            expect(json_response).to include(expected_date => 1)
          end
        end
      end

      describe 'tracking unique visits' do
        let(:target_id) { 'p_analytics_issues' }

        it 'tracks unique visit if the format is HTML' do
          expect(Gitlab::Redis::HLL).to receive(:add).with(hash_including(key: a_string_including(target_id)))
          allow(Gitlab::Redis::HLL).to receive(:add)

          get path
        end

        it 'tracks unique visit if DNT is not enabled' do
          expect(Gitlab::Redis::HLL).to receive(:add)
            .with(hash_including(key: a_string_including(target_id), value: anything))
          allow(Gitlab::Redis::HLL).to receive(:add)

          get path, headers: { 'DNT' => '0' }
        end

        it 'does not track unique visit if DNT is enabled' do
          expect(Gitlab::Redis::HLL).not_to receive(:add)

          get path, headers: { 'DNT' => '1' }
        end

        it 'does not track unique visit if the format is JSON' do
          expect(Gitlab::Redis::HLL).not_to receive(:add)

          get path, params: { format: :json }
        end
      end

      it_behaves_like 'Snowplow event tracking with RedisHLL context' do
        subject { get path }

        let(:project) { analytics_project }
        let(:category) { described_class.name }
        let(:action) { 'perform_analytics_usage_action' }
        let(:namespace) { group }
        let(:label) { 'redis_hll_counters.analytics.analytics_total_unique_counts_monthly' }
        let(:property) { 'p_analytics_issues' }
      end
    end
  end

  context 'when issues_analytics_rate_limit_enforce is disabled' do
    before do
      stub_feature_flags(issues_analytics_rate_limit_enforce: false)
    end

    it 'does not block requests over the limit' do
      2.times { get_chart_data }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end
end
