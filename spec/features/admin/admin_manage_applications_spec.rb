# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'admin manage applications', feature_category: :system_access do
  let_it_be(:new_application_path) { new_admin_application_path }
  let_it_be(:applications_path) { admin_applications_path }
  let_it_be(:index_path) { admin_applications_path }

  before do
    admin = create(:admin)
    sign_in(admin)
    enable_admin_mode!(admin)
  end

  include_examples 'manage applications'

  describe 'fine-grained permissions', :js do
    include ListboxHelpers

    let_it_be(:group) { create(:group, name: 'Widgets') }
    let_it_be(:other_group) { create(:group, name: 'Gadgets') }

    describe 'creating an application' do
      before do
        visit new_admin_application_path

        fill_in :authn_oauth_application_name, with: 'MCP application'
        fill_in :authn_oauth_application_redirect_uri, with: 'https://example.com/callback'
        check :authn_oauth_application_scopes_mcp
      end

      it 'declares permissions on all groups and projects and on the instance', :aggregate_failures do
        choose 'All groups and projects I have access to'
        expect(page).to have_no_button 'Add group or project'

        select_permission(category: 'Groups', resource: 'Avatar', action: 'Read')

        within_testid('access-selector') do
          click_button 'Global'
        end

        select_permission(category: 'Organizations', resource: 'Organization', action: 'Read')

        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        expect(page).to have_text 'Tokens cannot use the MCP server without a user-level scope'
        within_testid('granular-scopes') do
          expect(page).to have_text('All groups and projects I have access to, including future ones')
          expect(page).to have_text('Avatar: Read')
          expect(page).to have_text('Global permissions')
          expect(page).to have_text('Organization: Read')
        end
      end

      it 'declares permissions on a group the administrator selects', :aggregate_failures do
        choose 'Only specific groups or projects I have access to'
        click_button 'Add group or project'
        select_listbox_item group.full_path, exact_text: true

        select_permission(category: 'Groups', resource: 'Avatar', action: 'Read')

        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        within_testid('granular-scopes') do
          expect(page).to have_text("#{group.full_path} Group")
          expect(page).to have_text('Avatar: Read')
        end
      end

      it 'renders the refused set with the reason and the entered permissions', :aggregate_failures do
        choose 'Only specific groups or projects I have access to'
        click_button 'Add group or project'
        select_listbox_item other_group.full_path, exact_text: true
        select_permission(category: 'Groups', resource: 'Avatar', action: 'Read')

        other_group.destroy!
        click_on 'Save application'

        expect(page).to have_text 'A selected group or project cannot be a boundary for this application.'
        expect(page).to have_field(:authn_oauth_application_name, with: 'MCP application')
        expect(page).to have_css('[data-testid="selected-resource"]', text: 'Avatar')
        expect(Authn::OauthApplication.find_by(name: 'MCP application')).to be_nil
      end

      it 'creates a legacy application when nothing is selected' do
        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        expect(page).to have_no_text 'Fine-grained permissions'
      end
    end

    describe 'editing an application' do
      let_it_be_with_reload(:application) do
        create(:oauth_application, :granular, :without_owner, scopes: 'api',
          boundary: Authz::Boundary.for(Authz::GranularScope::Access::ALL_MEMBERSHIPS), permissions: :read_avatar)
      end

      before do
        visit edit_admin_application_path(application)
      end

      it 'shows the declared set' do
        expect(page).to have_checked_field('All groups and projects I have access to')
        expect(page).to have_css('[data-testid="selected-resource"]', text: 'Avatar')
      end

      it 'narrows the set to a selected group', :aggregate_failures do
        choose 'Only specific groups or projects I have access to'
        click_button 'Add group or project'
        select_listbox_item group.full_path, exact_text: true

        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        within_testid('granular-scopes') do
          expect(page).to have_text("#{group.full_path} Group")
          expect(page).to have_text('Avatar: Read')
        end
        expect(application.granular_scopes.map(&:namespace_id)).to eq([group.id])
      end

      it 'clears the set and makes the application legacy', :aggregate_failures do
        click_button 'Remove Avatar'

        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        expect(page).to have_no_text 'Fine-grained permissions'
        expect(application.reload.scopes.to_a).to eq(['api'])
      end
    end
  end

  def select_permission(category:, resource:, action:)
    within_testid('resource-tree') do
      click_button "Toggle #{category} category"
      check resource
    end

    within(find_by_testid('selected-resource', text: resource)) do
      click_button 'Select permissions'
      select_listbox_item action
    end
  end
end
