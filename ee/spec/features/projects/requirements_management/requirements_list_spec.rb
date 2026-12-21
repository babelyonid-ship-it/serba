# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Requirements list', :js, feature_category: :requirements_management do
  let_it_be(:user) { create(:user) }
  let_it_be(:user_guest) { create(:user) }
  let_it_be(:project) { create(:project, maintainers: user, guests: user_guest) }
  let_it_be(:public_project) { create(:project, :public) }
  let_it_be(:requirement1) { create(:work_item, :requirement, project: project, title: 'Some requirement-1', description: 'Sample description', author: user, created_at: 5.days.ago, updated_at: 2.days.ago).requirement }
  let_it_be(:requirement2) { create(:work_item, :requirement, project: project, title: 'Some requirement-2', description: 'Sample description', author: user, created_at: 6.days.ago, updated_at: 2.days.ago).requirement }
  let_it_be(:requirement3) { create(:work_item, :requirement, project: project, title: 'Some requirement-3', description: 'Sample description', author: user, created_at: 7.days.ago, updated_at: 2.days.ago).requirement }
  let_it_be(:requirement_archived) { create(:work_item, :requirement, project: project, title: 'Some requirement-3', description: 'Sample description', state: :closed, author: user, created_at: 8.days.ago, updated_at: 2.days.ago).requirement }

  def create_requirement(title)
    page.within('.requirements-list-container') do
      click_button 'New requirement'
    end

    page.within('.requirement-form-drawer') do
      find('input#issuable-title').native.send_keys title
      click_button 'Create requirement'

      wait_for_all_requests
    end
  end

  before do
    stub_licensed_features(requirements: true)

    sign_in(user)
  end

  context 'when requirements exist for the project' do
    before do
      visit project_requirements_management_requirements_path(project)

      wait_for_requests
    end

    it 'shows the requirements in the navigation sidebar' do
      within_testid('super-sidebar') do
        expect(page).to have_css('a[aria-current="page"]', text: 'Requirements')
      end
    end

    it 'shows requirements tabs for each status type' do
      page.within('.gl-tabs') do
        expect(page).to have_css('li > a[data-testid="state-opened"]')
        expect(find('li > a[data-testid="state-opened"] .badge')).to have_text('3')

        expect(page).to have_css('li > a[data-testid="state-archived"]')
        expect(find('li > a[data-testid="state-archived"] .badge')).to have_text('1')

        expect(page).to have_css('li > a[data-testid="state-all"]')
        expect(find('li > a[data-testid="state-all"] .badge')).to have_text('4')
      end
    end

    it 'shows filtered search input' do
      page.within('.requirements-list-container .vue-filtered-search-bar-container') do
        expect(page).to have_css('.gl-search-box-by-click')
        expect(page.find('.gl-filtered-search-term-input')[:placeholder]).to eq('Search requirements')

        click_button 'Created date'
        expect(page).to have_css('[role="option"]', count: 2)
      end
    end

    context 'with the filtered search input' do
      it 'shows filter tokens author and status' do
        page.within('.vue-filtered-search-bar-container .gl-search-box-by-click') do
          page.find('input').click

          expect(page.find('.gl-filtered-search-suggestion-list')).to have_css('li', count: 2)
          page.within('.gl-filtered-search-suggestion-list') do
            expect(page.find('li:nth-child(2)')).to have_text('Author')
            expect(page.find('li:nth-child(3)')).to have_text('Status')
          end
        end
      end

      it 'shows options `satisfied`, `failed` and `missing` for status token' do
        page.within('.vue-filtered-search-bar-container .gl-search-box-by-click') do
          page.find('input').click
          page.find('.gl-filtered-search-suggestion-list li:nth-child(3)').click

          expect(page.find('.gl-filtered-search-suggestion-list')).to have_css('li', count: 3)
          page.within('.gl-filtered-search-suggestion-list') do
            expect(page.find('li:nth-child(2)')).to have_text('Satisfied')
            expect(page.find('li:nth-child(3)')).to have_text('Failed')
            expect(page.find('li:nth-child(4)')).to have_text('Missing')
          end
        end
      end
    end

    context 'with a new requirement' do
      it 'shows requirement create form when "New requirement" button is clicked' do
        page.within('.requirements-list-container') do
          click_button 'New requirement'
        end

        page.within('.requirements-list-container') do
          expect(page).to have_css('.requirement-form-drawer')
        end
      end

      it 'disables new requirement button while create form is open' do
        page.within('.requirements-list-container') do
          click_button 'New requirement'
          # `have_button(disabled:)` rather than reading the native attribute: this is a GlButton,
          # which signals unavailability with `aria-disabled`. Capybara's filter knows both forms.
          expect(page).to have_button('New requirement', disabled: true)
        end
      end

      it 'creates new requirement' do
        requirement_title = 'Foobar'

        create_requirement(requirement_title)

        page.within('.requirements-list-container') do
          expect(page).to have_css('li.requirement', count: 4)
          page.within('.requirements-list li.requirement', match: :first) do
            expect(page.find('.issue-title-text')).to have_text(requirement_title)
          end
        end
      end

      it 'updates requirements count in nav sidebar and opened and all tab badges' do
        page.within('.gl-tabs') do
          expect(find('li > a[data-testid="state-opened"] .badge')).to have_text('3')
          expect(find('li > a[data-testid="state-all"] .badge')).to have_text('4')
        end

        create_requirement('Foobar')

        page.within('.gl-tabs') do
          expect(find('li > a[data-testid="state-opened"] .badge')).to have_text('4')
          expect(find('li > a[data-testid="state-all"] .badge')).to have_text('5')
        end
      end
    end

    context 'on the open tab' do
      it 'shows button "New requirement"' do
        page.within('.requirements-list-container') do
          expect(page).to have_button(class: 'js-new-requirement')
          expect(find('button.js-new-requirement')).to have_text('New requirement')
        end
      end

      it 'shows list of all open requirements' do
        page.within('.requirements-list-container .requirements-list') do
          expect(page).to have_css('li.requirement', count: 3)
        end
      end

      it 'shows title, metadata and actions within each requirement item' do
        page.within('.requirements-list li.requirement', match: :first) do
          expect(page).to have_text("##{requirement1.iid}")
          expect(page).to have_text("REQ-#{requirement1.requirement_issue.iid}")
          expect(page.find('.issue-title-text')).to have_text(requirement1.title)
          expect(page.find('.issuable-authored')).to have_text('created 5 days ago by')
          expect(page.find('.author')).to have_text(user.name)
          expect(page.find('.requirement-controls')).to have_css('li.requirement-edit button[title="Edit"]')
          expect(page.find('.requirement-controls')).to have_css('li.requirement-archive button[title="Archive"]')
          expect(page.find('.issuable-updated-at')).to have_text('updated 2 days ago')
        end
      end

      it 'shows title and description along with edit button in drawer' do
        find('.requirements-list li.requirement', match: :first).click

        page.within('.requirement-form-drawer') do
          expect(page.find('.title-container')).to have_text(requirement1.title)
          expect(page.find('.title-container')).to have_button(class: 'btn-edit')
          expect(page.find('.description')).to have_text(requirement1.description)
        end
      end

      it 'shows edit form when edit button is clicked for a requirement' do
        page.within('.requirements-list li.requirement', match: :first) do
          find('li.requirement-edit').click_button(title: 'Edit')
        end

        page.within('.requirement-form-drawer') do
          expect(page.find('.gl-drawer-header', match: :first)).to have_text("##{requirement1.iid}")
          expect(page.find('input#issuable-title')['value']).to have_text(requirement1.title)
          expect(page.find('textarea#issuable-description')['value']).to have_text(requirement1.description)
          expect(page.find('input[type="checkbox"]')['checked']).to eq(requirement1.last_test_report_state)
          expect(page.find('.js-requirement-save')).to have_text('Save changes')
        end
      end

      it 'archives a requirement' do
        page.within('.requirements-list li.requirement', match: :first) do
          find('li.requirement-archive').click_button(title: 'Archive')

          wait_for_requests
        end

        expect(page.find('.requirements-list-container')).to have_css('li.requirement', count: 2)
        page.within('.gl-tabs') do
          expect(find('li > a[data-testid="state-opened"] .badge')).to have_text('2')
          expect(find('li > a[data-testid="state-archived"] .badge')).to have_text('2')
        end
      end
    end

    context 'on the archived tab' do
      before do
        find('li > a[data-testid="state-archived"]').click

        wait_for_requests
      end

      it 'does not show button "New requirement"' do
        expect(page).to have_no_css('.requirements-list-container button.js-new-requirement')
      end

      it 'shows list of all archived requirements' do
        page.within('.requirements-list-container .requirements-list') do
          expect(page).to have_css('li.requirement', count: 1)
        end
      end

      it 'shows title, metadata and actions within each requirement item' do
        page.within('.requirements-list li.requirement', match: :first) do
          expect(page).to have_text("##{requirement_archived.iid}")
          expect(page).to have_text("REQ-#{requirement_archived.requirement_issue.iid}")
          expect(page.find('.issue-title-text')).to have_text(requirement_archived.title)
          expect(page.find('.issuable-authored')).to have_text('created 1 week ago by')
          expect(page.find('.author')).to have_text(user.name)
          expect(page.find('.requirement-controls')).to have_css('li.requirement-reopen button', text: 'Reopen')
          expect(page.find('.issuable-updated-at')).to have_text('updated 2 days ago')
        end
      end

      it 'reopens a requirement' do
        page.within('.requirements-list li.requirement', match: :first) do
          find('li.requirement-reopen').click_button

          wait_for_requests
        end

        expect(page.find('.requirements-list-container')).to have_css('li.requirement', count: 0)
        page.within('.gl-tabs') do
          expect(find('li > a[data-testid="state-opened"] .badge')).to have_text('4')
          expect(find('li > a[data-testid="state-archived"] .badge')).to have_text('0')
        end
      end
    end

    context 'on the all tab' do
      before do
        find('li > a[data-testid="state-all"]').click

        wait_for_requests
      end

      it 'does not show button "New requirement"' do
        expect(page).to have_no_css('.requirements-list-container button.js-new-requirement')
      end

      it 'shows list of all requirements' do
        page.within('.requirements-list-container .requirements-list') do
          expect(page).to have_css('li.requirement', count: 4)
        end
      end
    end

    context 'with filtered search' do
      it 'shows filtered search input field' do
        page.within('.vue-filtered-search-bar-container') do
          expect(page).to have_field(class: 'gl-filtered-search-term-input')
        end
      end

      it 'shows sort dropdown' do
        page.within('.vue-filtered-search-bar-container') do
          expect(page).to have_button('Created date')
        end
      end
    end
  end

  context 'when accessing project as guest user' do
    before do
      sign_in(user_guest)
      visit project_requirements_management_requirements_path(project)

      wait_for_requests
    end

    it 'open tab does not show button "New requirement"' do
      expect(page).to have_no_css('.requirements-list-container button.js-new-requirement')
    end
  end

  context 'when accessing project as logged out user' do
    before do
      sign_out user

      visit project_requirements_management_requirements_path(public_project)
      wait_for_requests
    end

    it 'renders the empty state' do
      expect(page).to have_css('[data-testid="requirements-empty-state"]')
    end
  end
end
