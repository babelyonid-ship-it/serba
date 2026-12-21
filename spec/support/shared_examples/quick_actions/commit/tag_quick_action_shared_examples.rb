# frozen_string_literal: true

RSpec.shared_examples 'tag quick action' do
  context "post note to existing commit" do
    it 'tags this commit' do
      add_note("/tag #{tag_name} #{tag_message}")

      expect(page).to have_text %(Tagged this commit to #{tag_name} with "#{tag_message}".)
      expect(page).to have_text "tagged commit #{truncated_commit_sha}"
      expect(page).to have_text tag_name

      visit project_tag_path(project, tag_name)
      expect(page).to have_text tag_name
      expect(page).to have_text tag_message
      expect(page).to have_text truncated_commit_sha
    end
  end

  context 'preview', :js do
    it 'removes quick action from note and explains it' do
      preview_note("/tag #{tag_name} #{tag_message}")

      expect(page).to have_no_text '/tag'
      expect(page).to have_text %(Tags this commit to #{tag_name} with "#{tag_message}")
      expect(page).to have_text tag_name
    end
  end
end
