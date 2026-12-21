# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Thread Comments Issue', :js, feature_category: :source_code_management do
  include Spec::Support::Helpers::ModalHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project) }
  let(:issue) { create(:issue, project: project) }

  before_all do
    project.add_maintainer(user)
  end

  before do
    sign_in(user)

    visit project_issue_path(project, issue)
  end

  it 'clicking "Comment and close issue" will post a comment and close the issue, and reopen issue' do
    fill_in 'Add a reply', with: 'Close me!'
    click_button 'Comment and close issue'

    expect(page).to have_css('.gl-badge', text: 'Closed')
    expect(page).to have_css('.note', text: 'Close me!')

    fill_in 'Add a reply', with: 'Reopen me!'
    click_button 'Comment and reopen issue'

    expect(page).to have_css('.gl-badge', text: 'Open')
    expect(page).to have_css('.note', text: 'Reopen me!')
  end

  context 'when the comment contains a secret' do
    let(:secret_comment) { "Token glpat-#{'a' * 20}" }

    it 'does not close the issue when the user chooses to edit the comment' do
      fill_in 'Add a reply', with: secret_comment

      accept_gl_confirm('Warning: Potential secret detected', button_text: 'Edit comment') do
        click_button 'Comment and close issue'
      end

      expect(issue.reload).to be_opened
      expect(page).to have_field('Add a reply', with: secret_comment)
      expect(page).to have_no_css('.note', text: secret_comment)
    end

    it 'closes the issue and posts the comment when the user confirms' do
      fill_in 'Add a reply', with: secret_comment

      accept_gl_confirm(button_text: 'Add comment') do
        click_button 'Comment and close issue'
      end

      expect(page).to have_css('.gl-badge', text: 'Closed')
      expect(page).to have_css('.note', text: secret_comment)
      expect(issue.reload).to be_closed
    end
  end
end
