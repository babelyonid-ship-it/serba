# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Monitor dropdown sidebar', :js, feature_category: :shared do
  let_it_be_with_reload(:project) { create(:project, :internal, :repository) }
  let_it_be(:user) { create(:user) }

  before do
    stub_feature_flags(hide_incident_management_features: false)
    stub_feature_flags(hide_error_tracking_features: false)

    sign_in(user)

    project.update!(service_desk_enabled: true)
    allow(::ServiceDesk).to receive(:supported?).and_return(true)
  end

  shared_examples 'shows common Monitor menu item based on the access level' do
    using RSpec::Parameterized::TableSyntax

    let(:enabled) { Featurable::PRIVATE }
    let(:disabled) { Featurable::DISABLED }

    let(:link_shown) { have_link('Incidents') }
    let(:link_hidden) { have_no_link('Incidents', visible: :all) }

    where(:monitor_level, :link_matcher) do
      ref(:enabled)  | ref(:link_shown)
      ref(:disabled) | ref(:link_hidden)
    end

    with_them do
      it 'renders when expected to' do
        project.project_feature.update_attribute(:monitor_access_level, monitor_level)

        visit project_work_items_path(project)

        click_button('Monitor')

        within_testid('super-sidebar') do
          expect(page).to link_matcher
        end
      end
    end
  end

  shared_examples 'monitor sub menu visibility based on feature flag' do
    context "when hide_incident_management_features feature is enabled" do
      before do
        stub_feature_flags(hide_incident_management_features: true)
        stub_feature_flags(hide_error_tracking_features: true)
      end

      it 'does not show the incident menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_no_link('Incidents', href: project_incidents_path(project))
      end

      it 'does not show the alert menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_no_link('Alerts', href: project_alert_management_index_path(project))
      end

      it 'does not show the error tracking menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_no_link('Error Tracking', href: project_error_tracking_index_path(project))
      end
    end

    context "when hide_incident_management_features feature is disabled" do
      let(:role) { :developer }

      before do
        stub_feature_flags(hide_incident_management_features: false)
        stub_feature_flags(hide_error_tracking_features: false)
      end

      it 'shows the incident menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_link('Incidents', href: project_incidents_path(project))
      end

      it 'shows the alert menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_link('Alerts', href: project_alert_management_index_path(project))
      end

      it 'shows the error tracking menu' do
        visit project_work_items_path(project)
        click_button('Monitor')
        expect(page).to have_link('Error Tracking', href: project_error_tracking_index_path(project))
      end
    end
  end

  context 'when user is not a member' do
    let(:access_level) { ProjectFeature::PUBLIC }

    before do
      project.project_feature.update_attribute(:monitor_access_level, access_level)
      visit project_work_items_path(project)
      click_button('Monitor')
    end

    it 'has the correct `Monitor` and `Operate` menu items' do
      expect(page).to have_link('Incidents', href: project_incidents_path(project))

      click_button('Operate')

      expect(page).to have_link('Environments', href: project_environments_path(project))

      expect(page).to have_no_link('Alerts', href: project_alert_management_index_path(project), visible: :all)
      expect(page).to have_no_link('Error Tracking', href: project_error_tracking_index_path(project), visible: :all)
      expect(page).to have_no_link('Kubernetes clusters', href: project_clusters_path(project), visible: :all)
    end

    context 'when monitor project feature is PRIVATE' do
      let(:access_level) { ProjectFeature::PRIVATE }

      it 'does not show common items of the `Monitor` menu' do
        expect(page).to have_no_link('Error Tracking', href: project_incidents_path(project), visible: :all)
      end
    end

    context 'when monitor project feature is DISABLED' do
      let(:access_level) { ProjectFeature::DISABLED }

      it 'does not show the `Incidents` menu' do
        expect(page).to have_no_link('Error Tracking', href: project_incidents_path(project), visible: :all)
      end
    end
  end

  context 'when user has guest role' do
    let(:role) { :guest }

    before do
      project.add_role(user, role)
    end

    it 'has the correct `Monitor` and `Operate` menu items' do
      visit project_work_items_path(project)

      click_button('Monitor')

      expect(page).to have_link('Incidents', href: project_incidents_path(project))

      click_button('Operate')

      expect(page).to have_link('Environments', href: project_environments_path(project))

      expect(page).to have_no_link('Alerts', href: project_alert_management_index_path(project), visible: :all)
      expect(page).to have_no_link('Error Tracking', href: project_error_tracking_index_path(project), visible: :all)
      expect(page).to have_no_link('Kubernetes clusters', href: project_clusters_path(project), visible: :all)
    end

    it_behaves_like 'shows common Monitor menu item based on the access level'
    it_behaves_like 'monitor sub menu visibility based on feature flag'
  end

  context 'when user has reporter role' do
    let(:role) { :reporter }

    before do
      project.add_role(user, role)
    end

    it 'has the correct `Monitor` and `Operate` menu items' do
      visit project_work_items_path(project)

      click_button('Monitor')

      expect(page).to have_link('Incidents', href: project_incidents_path(project))
      expect(page).to have_link('Error Tracking', href: project_error_tracking_index_path(project))

      click_button('Operate')

      expect(page).to have_link('Environments', href: project_environments_path(project))

      expect(page).to have_no_link('Alerts', href: project_alert_management_index_path(project), visible: :all)
      expect(page).to have_no_link('Kubernetes clusters', href: project_clusters_path(project), visible: :all)
    end

    it_behaves_like 'shows common Monitor menu item based on the access level'
    it_behaves_like 'monitor sub menu visibility based on feature flag'
  end

  context 'when user has developer role' do
    let(:role) { :developer }

    before do
      project.add_role(user, role)
    end

    it 'has the correct `Monitor` and `Operate` menu items' do
      visit project_work_items_path(project)

      click_button('Monitor')

      expect(page).to have_link('Alerts', href: project_alert_management_index_path(project))
      expect(page).to have_link('Incidents', href: project_incidents_path(project))
      expect(page).to have_link('Error Tracking', href: project_error_tracking_index_path(project))

      click_button('Operate')

      expect(page).to have_link('Environments', href: project_environments_path(project))
      expect(page).to have_link('Kubernetes clusters', href: project_clusters_path(project))
    end

    it_behaves_like 'shows common Monitor menu item based on the access level'
    it_behaves_like 'monitor sub menu visibility based on feature flag'
  end

  context 'when user has maintainer role' do
    let(:role) { :maintainer }

    before do
      project.add_role(user, role)
    end

    it 'has the correct `Monitor` and `Operate` menu items' do
      visit project_work_items_path(project)

      click_button('Monitor')

      expect(page).to have_link('Alerts', href: project_alert_management_index_path(project))
      expect(page).to have_link('Incidents', href: project_incidents_path(project))
      expect(page).to have_link('Error Tracking', href: project_error_tracking_index_path(project))

      click_button('Operate')

      expect(page).to have_link('Environments', href: project_environments_path(project))
      expect(page).to have_link('Kubernetes clusters', href: project_clusters_path(project))
    end

    it_behaves_like 'shows common Monitor menu item based on the access level'
    it_behaves_like 'monitor sub menu visibility based on feature flag'
  end
end
