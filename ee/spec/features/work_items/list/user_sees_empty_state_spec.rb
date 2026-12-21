# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Issues', :js, feature_category: :planning_views do
  let_it_be(:project) { create(:project, :private) }
  let_it_be(:auditor) { create(:user, auditor: true) }
  let_it_be(:user) { create(:user) }

  shared_examples 'empty state with "New item" link' do
    it 'shows empty state with "New item" link visible' do
      visit project_work_items_path(project)

      expect(page).to have_text('Track bugs, plan features, and organize your efforts with work items')
      expect(page).to have_link('New item', exact: true)
    end
  end

  shared_examples 'empty state without "New item" link' do
    it 'shows empty state with "New item" link not visible' do
      visit project_work_items_path(project)

      expect(page).to have_text('Track bugs, plan features, and organize your efforts with work items')
      expect(page).to have_no_link('New item', exact: true)
    end
  end

  context 'when signed in user is an Auditor' do
    before do
      sign_in(auditor)
    end

    context 'when user is not a member of the project' do
      it_behaves_like 'empty state without "New item" link'
    end

    context 'when user is a member of the project' do
      before_all do
        project.add_guest(auditor)
      end

      it_behaves_like 'empty state with "New item" link'
    end
  end
end
