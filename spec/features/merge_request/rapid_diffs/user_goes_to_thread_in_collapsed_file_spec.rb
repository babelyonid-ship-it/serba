# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Merge request > User goes to a thread in a collapsed file', :js,
  feature_category: :code_review_workflow do
  let_it_be(:base_lines) { (1..40).map { |i| "line #{i}" } }
  let_it_be(:note_text) { 'Should this be configurable?' }

  let_it_be(:project) do
    create(:project, :custom_repo, files: {
      'a_first.txt' => "#{base_lines.join("\n")}\n",
      'z_second.txt' => "#{base_lines.join("\n")}\n"
    })
  end

  let_it_be(:user) { project.creator }

  let_it_be(:merge_request) do
    repo = project.repository
    repo.add_branch(user, 'feature-src', project.default_branch)

    %w[a_first.txt z_second.txt].each do |path|
      repo.update_file(user, path, "#{base_lines.join("\n")}\nadded line\n",
        message: "Change #{path}", branch_name: 'feature-src')
    end

    create(:merge_request, source_project: project, target_project: project,
      source_branch: 'feature-src', target_branch: project.default_branch)
  end

  before_all do
    position = Gitlab::Diff::Position.new(old_path: 'z_second.txt', new_path: 'z_second.txt',
      old_line: nil, new_line: 41, diff_refs: merge_request.diff_refs)
    create(:diff_note_on_merge_request, noteable: merge_request, project: project, author: user,
      position: position, note: note_text)
  end

  before do
    sign_in(user)
    visit(diffs_project_merge_request_path(project, merge_request))
  end

  it 'expands the file every time the unresolved threads counter is clicked' do
    counter = find_by_testid('file-unresolved-threads-count')
    file = find('diff-file', text: 'z_second.txt')
    expect(file).to have_text(note_text)

    # The first click also sets the URL hash, which makes Chrome open the file by itself.
    # The second click keeps the same hash, so only the app can expand the file.
    2.times do
      file.click_button(_('Hide file contents'))
      expect(file).to have_no_text(note_text)

      counter.click

      expect(file).to have_text(note_text)
    end
  end
end
