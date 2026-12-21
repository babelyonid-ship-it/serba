# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User scrolls to deep-linked note', feature_category: :team_planning do
  let_it_be(:project) { create(:project, :public, :repository) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:comment_1) { create(:note_on_issue, noteable: issue, project: project, note: 'written first') }
  let_it_be(:comments) { create_list(:note_on_issue, 20, noteable: issue, project: project, note: 'spacer note') }

  context 'on issue page', :js do
    let(:sticky_header_selector) { '[data-testid="base-layout-sticky-header"]' }
    let(:target_note_selector) { "#note_#{comment_1.id}" }

    it 'on comment' do
      visit project_issue_path(project, issue, anchor: "note_#{comment_1.id}")

      expect(page).to have_css(target_note_selector, text: comment_1.note)
      expect(page).to have_css(sticky_header_selector, visible: :visible)

      positions = nil

      begin
        # Retry so the sticky header transition and scroll settling don't make this flaky.
        wait_for('comment top aligned with the bottom of the sticky header') do
          positions = header_and_comment_positions

          (positions['commentTop'] - positions['headerBottom']).abs <= 1
        end
      rescue RuntimeError
        # Fail with both values instead of a bare "Condition not met".
        expect(positions['commentTop']).to be_within(1).of(positions['headerBottom'])
      end
    end
  end

  def header_and_comment_positions
    evaluate_script(<<~JS)
      (() => {
        const header = document.querySelector('#{sticky_header_selector}');
        const comment = document.querySelector('#{target_note_selector}');

        return {
          headerBottom: header.getBoundingClientRect().bottom,
          commentTop: comment.getBoundingClientRect().top
        };
      })()
    JS
  end
end
