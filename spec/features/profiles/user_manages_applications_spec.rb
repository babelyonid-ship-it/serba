# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User manages applications', feature_category: :user_profile do
  let_it_be(:user) { create(:user) }
  let_it_be(:new_application_path) { user_settings_applications_path }
  let_it_be(:index_path) { oauth_applications_path }

  before do
    sign_in(user)
  end

  include_examples 'manage applications'

  describe 'fine-grained permissions', :js do
    include ListboxHelpers

    let_it_be(:user) { create(:user, :with_namespace) }
    let_it_be(:group) { create(:group, :private, name: 'Widgets', guests: user) }

    let(:granular_oauth_tokens_enabled) { true }

    before do
      stub_feature_flags(granular_oauth_tokens: granular_oauth_tokens_enabled)
    end

    context 'when adding an application' do
      before do
        visit oauth_applications_path
        click_button 'Add new application'

        fill_in :authn_oauth_application_name, with: 'MCP application'
        fill_in :authn_oauth_application_redirect_uri, with: 'https://foo.bar/callback'
      end

      it 'creates an application with permissions on all memberships and on the user', :aggregate_failures do
        select_permission(category: 'Groups', resource: 'Avatar', action: 'Read')

        click_on 'Save application'

        expect(page).to have_text('Set group and project access.')
        expect(page).to have_no_text 'Application ID'

        choose 'All groups and projects I have access to', allow_label_click: true

        within_testid('access-selector') do
          click_button 'User'
        end

        select_permission(category: 'Duo', resource: 'MCP tool', action: 'Execute')

        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        within_testid('granular-scopes') do
          expect(page).to have_text('All groups and projects I have access to, including future ones')
          expect(page).to have_text('Avatar: Read')
          expect(page).to have_text('MCP tool: Execute')
        end
      end

      it 'searches the groups and projects the user is a member of', :aggregate_failures do
        choose 'Only specific groups or projects I have access to', allow_label_click: true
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

      context 'when the feature flag is disabled' do
        let(:granular_oauth_tokens_enabled) { false }

        it 'does not offer fine-grained permissions' do
          expect(page).to have_no_text 'Fine-grained permissions'
        end
      end
    end

    context 'when editing an application' do
      let_it_be_with_reload(:application) do
        create(:oauth_application, :granular, owner: user, scopes: 'api',
          boundary: Authz::Boundary.for(group), permissions: :read_avatar)
      end

      before do
        visit edit_oauth_application_path(application)
      end

      it 'shows the declared set and amends it', :aggregate_failures do
        expect(page).to have_checked_field('authn_oauth_application_scopes_api')
        expect(page).to have_checked_field('Only specific groups or projects I have access to')
        expect(find_by_testid('selected-namespaces')).to have_text(group.full_path)
        expect(page).to have_css('[data-testid="selected-resource"]', text: 'Avatar')

        choose 'All groups and projects I have access to', allow_label_click: true
        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        within_testid('granular-scopes') do
          expect(page).to have_text('All groups and projects I have access to, including future ones')
          expect(page).to have_text('Avatar: Read')
        end
        expect(application.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id] })
          .to eq([['all_memberships', nil]])
      end

      it 'clears the declared set', :aggregate_failures do
        click_button 'Remove Avatar'
        click_button "Remove group #{group.name}"
        click_on 'Save application'

        expect(page).to have_text 'Application ID'
        expect(page).to have_no_text 'Fine-grained permissions'
        expect(application.reload.scopes.to_a).to eq(['api'])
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
end
