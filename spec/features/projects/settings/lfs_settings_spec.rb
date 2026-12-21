# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Projects > Settings > LFS settings', feature_category: :source_code_management do
  let(:project) { create(:project) }
  let(:user) { create(:user) }
  let(:role) { :maintainer }

  context 'for LFS enabled setting' do
    before do
      allow(Gitlab.config.lfs).to receive(:enabled).and_return(true)

      sign_in(user)
      project.add_role(user, role)
    end

    context 'for maintainer' do
      let(:role) { :maintainer }

      it 'displays the correct elements', :js do
        visit edit_project_path(project)

        expect(page).to have_text('Git Large File Storage')
        expect(page).to have_css('input[name="project[lfs_enabled]"] + button', visible: :visible)
      end
    end
  end
end
