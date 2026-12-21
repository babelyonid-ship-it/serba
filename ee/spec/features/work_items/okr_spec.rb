# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'OKR', :js, feature_category: :portfolio_management do
  include ListboxHelpers

  let_it_be_with_refind(:user) { create(:user, name: 'Sherlock Holmes') }
  let_it_be_with_refind(:group) { create(:group, :public) }
  let_it_be_with_refind(:project) { create(:project, :public, namespace: group) }
  let_it_be_with_refind(:objective) { create(:work_item, :objective, project: project) }
  let_it_be_with_refind(:key_result) { create(:work_item, :key_result, project: project) }
  let(:list_path) { project_issues_path(project) }

  before_all do
    group.add_developer(user)
  end

  before do
    sign_in(user)

    stub_licensed_features(okrs: true, issuable_health_status: true, blocked_work_items: true)
    stub_feature_flags(okrs_mvc: true)
  end

  context 'for objective' do
    let(:work_item) { objective }
    let(:work_items_path) { project_work_item_path(project, objective.iid) }

    before do
      visit work_items_path
    end

    # Type-agnostic widgets (comments, description, award emoji, labels, assignees, linked
    # items, blocking relationships) are covered for issues in spec/features/work_items/detail/,
    # ee/spec/features/work_items/detail/ and ee/spec/frontend/integration/work_items/.
    it_behaves_like 'work items title'
    it_behaves_like 'work items toggle status button'
    it_behaves_like 'work items progress'
    it_behaves_like 'work items health status'
    it_behaves_like 'work items parent', :objective

    describe 'work items hierarchy' do
      context 'in child metadata' do
        it 'displays progress of 0% by default, in tree and modal' do
          # https://gitlab.com/gitlab-org/gitlab/-/issues/467207
          allow(Gitlab::QueryLimiting::Transaction).to receive(:threshold).and_return(300)

          create_okr('Objective', 'Objective 2')

          within_testid('work-item-tree') do
            expect(page).to have_text('Objective 2')
            expect(page).to have_text('0%')

            click_link 'Objective 2'
          end

          wait_for_all_requests

          within_testid('work-item-detail-panel') do
            expect(page).to have_text('0%')
          end
        end
      end

      it 'creates key result' do
        # https://gitlab.com/gitlab-org/gitlab/-/issues/467207
        allow(Gitlab::QueryLimiting::Transaction).to receive(:threshold).and_return(300)

        create_okr('Key Result', 'KR 2')

        expect(find_by_testid('work-item-tree')).to have_text('KR 2')
      end
    end
  end

  context 'for keyresult' do
    let(:work_item) { key_result }
    let(:work_items_path) { project_work_item_path(project, key_result.iid) }

    before do
      visit work_items_path
    end

    # See the objective context for where the type-agnostic widgets are covered.
    it_behaves_like 'work items toggle status button'
    it_behaves_like 'work items progress'
    it_behaves_like 'work items health status'
    it_behaves_like 'work items parent', :objective
  end

  context 'for guest users' do
    before_all do
      project.add_guest(user)
    end

    before do
      sign_in(user)

      stub_licensed_features(okrs: true, issuable_health_status: true)
      stub_feature_flags(work_items: true, okrs_mvc: true)

      visit project_work_item_path(project, objective.iid)
    end

    it_behaves_like 'work items todos'
  end

  def create_okr(type, title)
    wait_for_all_requests

    within_testid('work-item-tree') do
      find_by_testid('add-tree-child-button').click
      click_button "New #{type.downcase}"
      wait_for_all_requests # wait for work items type to load

      fill_in 'Add a title', with: title

      click_button "Create #{type.downcase}"

      wait_for_all_requests
    end
  end
end
