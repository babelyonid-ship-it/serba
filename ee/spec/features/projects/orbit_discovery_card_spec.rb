# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project overview > GitLab Orbit discovery card', :js, :saas_gitlab_com_subscriptions,
  feature_category: :knowledge_graph do
  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:group) { create(:group, owners: user) }
  let_it_be(:project) { create(:project, :small_repo, group: group) }

  let(:trial) do
    ::Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :trial_eligible, credits_remaining: 0.0)
  end

  before do
    stub_licensed_features(orbit: true)
    stub_config(knowledge_graph: { 'enabled' => true })
    # The card stops showing after its last day, which must not start failing this spec.
    stub_const('Analytics::Orbit::DiscoveryCard::LAST_DAY', Date.tomorrow)
    # Experiments are not cached in tests, so the later events need to be told the group is assigned.
    stub_experiments(orbit_discovery_card: { variant: variant, assigned: true })
    allow(::Analytics::Orbit::Trial).to receive(:request_status_for).with(group).and_return(trial)

    sign_in(user)
    visit project_path(project)
  end

  context 'when the group is in the half that gets the card' do
    let(:variant) { :candidate }

    it 'leads the Owner to the GitLab Orbit settings of the group', :capture_snowplow_events do
      expect(page).to have_testid('orbit-discovery-card-text', text: 'View connections between projects')

      click_link 'Set up GitLab Orbit'

      expect(page).to have_current_path(group_settings_orbit_path(group), ignore_query: true)

      expect_snowplow_tracking_journey('orbit_discovery_card', variant: :candidate)
    end

    it 'hides the card and saves the dismissal' do
      click_button 'Dismiss GitLab Orbit offer'

      expect(page).to have_no_testid('orbit-discovery-card-text')

      wait_for('callout dismissed', polling_interval: 0.5) do
        user.callouts.exists?(feature_name: Analytics::Orbit::DiscoveryCard::CALLOUT)
      end
    end
  end

  context 'when the group is in the control half' do
    let(:variant) { :control }

    it 'shows no card and still enters the experiment', :capture_snowplow_events do
      expect(page).to have_testid('project-page-sidebar')
      # The browser asks about the card after the page has loaded, so leaving at once would cancel it.
      wait_for_snowplow_event(category: 'orbit_discovery_card', action: 'render', label: 'project_overview')
      expect(page).to have_no_testid('orbit-discovery-card-text')

      visit group_settings_orbit_path(group)

      expect_snowplow_tracking_journey('orbit_discovery_card', variant: :control)
    end
  end
end
