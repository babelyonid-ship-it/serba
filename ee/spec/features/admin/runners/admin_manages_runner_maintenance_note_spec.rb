# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Admin manages runner maintenance note', :js, feature_category: :fleet_visibility do
  let_it_be(:admin) { create(:admin) }
  let_it_be(:runner) { create(:ci_runner, :instance, maintenance_note: 'Owned by the build team.') }

  before do
    stub_licensed_features(runner_maintenance_note: true)

    sign_in(admin)
    enable_admin_mode!(admin)
  end

  it 'shows the maintenance note on the runner page' do
    visit admin_runner_path(runner)

    expect(page).to have_text(s_('Runners|Maintenance note'))
    expect(page).to have_text('Owned by the build team.')
  end

  it 'edits the maintenance note' do
    visit edit_admin_runner_path(runner)

    expect(page).to have_field(s_('Runners|Maintenance note'), with: 'Owned by the build team.')

    fill_in s_('Runners|Maintenance note'), with: 'Owned by the release team.'
    find('button:not([aria-disabled="true"])', text: _('Save changes')).click

    expect(page).to have_text(_('Changes saved.'))
    expect(page).to have_text('Owned by the release team.')
  end
end
