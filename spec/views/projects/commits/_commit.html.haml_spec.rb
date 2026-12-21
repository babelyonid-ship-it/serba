# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'projects/commits/_commit.html.haml', feature_category: :source_code_management do
  include RenderedHtml

  let_it_be_with_reload(:project) { create(:project, :repository) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real Gitaly repository for commits

  let(:template) { 'projects/commits/commit' }
  let(:commit) { project.repository.commit(ref) }

  before do
    allow(view).to receive(:current_application_settings).and_return(Gitlab::CurrentSettings.current_application_settings)
  end

  context 'with a signed commit' do
    let(:ref) { GpgHelpers::SIGNED_COMMIT_SHA }

    it 'does not display a loading spinner for GPG status' do
      render partial: template, formats: :html, locals: {
        project: project,
        ref: ref,
        commit: commit
      }

      expect(rendered_html.find('.js-loading-signature-badge')).to have_no_css('.gl-spinner')
    end
  end

  context 'with ci status' do
    let_it_be(:user) { create(:user) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- project.add_developer needs a persisted user
    let_it_be(:pipeline) do
      create( # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the view looks the pipeline up in the database by sha
        :ci_pipeline,
        ref: 'master',
        sha: project.repository.commit('master').id,
        status: 'success',
        project: project
      )
    end

    let(:ref) { 'master' }

    before do
      allow(view).to receive(:current_user).and_return(user)
    end

    context 'when pipelines are disabled' do
      before do
        allow(project).to receive(:builds_enabled?).and_return(false)
      end

      it 'does not display a ci status icon' do
        render partial: template, formats: :html, locals: {
          project: project,
          ref: ref,
          commit: commit
        }

        expect(rendered).to have_no_testid('ci-icon')
      end
    end

    context 'when pipelines are enabled' do
      context 'when user has access' do
        before_all do
          project.add_developer(user)
        end

        it 'displays a ci status icon' do
          render partial: template, formats: :html, locals: {
            project: project,
            ref: ref,
            commit: commit
          }

          expect(rendered).to have_css("[data-testid='ci-icon'][aria-label='Pipeline: passed']")
        end
      end

      context 'when user does not have access' do
        it 'does not display a ci status icon' do
          render partial: template, formats: :html, locals: {
            project: project,
            ref: ref,
            commit: commit
          }

          expect(rendered).to have_no_testid('ci-icon')
        end
      end
    end
  end

  describe 'short SHA' do
    let(:ref) { 'master' }
    let(:sha_label) { format(_('View commit %{commit_id}'), commit_id: commit.short_id) }

    it 'links to the commit with an accessible name' do
      render partial: template, formats: :html, locals: { project: project, ref: ref, commit: commit }

      expect(rendered).to have_link(commit.short_id, href: project_commit_path(project, commit))
      expect(rendered).to have_css("a[aria-label='#{sha_label}']", text: commit.short_id)
    end

    it 'carries the link data attributes of the title link' do
      render partial: template, formats: :html, locals: {
        project: project, ref: ref, commit: commit, link_data_attrs: { track_action: 'click_search_result' }
      }

      expect(rendered).to have_css(
        "a[aria-label='#{sha_label}'][data-track-action='click_search_result']"
      )
    end

    context 'with an unsaved merge request' do
      let(:merge_request) { build(:merge_request, source_project: project) }

      it 'links to the commit in the source project' do
        render partial: template, formats: :html, locals: { merge_request: merge_request, commit: commit }

        expect(rendered).to have_link(commit.short_id, href: project_commit_path(project, commit))
      end
    end

    context 'with a merge request' do
      let(:merge_request) { build_stubbed(:merge_request, source_project: project) }

      it 'links to the commit in the merge request' do
        render partial: template, formats: :html, locals: { merge_request: merge_request, commit: commit }

        expect(rendered).to have_link(
          commit.short_id,
          href: diffs_project_merge_request_path(project, merge_request, commit_id: commit.id)
        )
      end
    end
  end

  context 'when it is not blob page' do
    let(:ref) { 'master' }

    it 'does not render history button' do
      allow(view).to receive(:project_commits_path).and_return('/commits/123')
      render partial: template, formats: :html, locals: { project: project, ref: ref, commit: commit }

      expect(rendered).to have_no_css('#js-commit-history-link')
    end
  end

  context 'when it is blob page' do
    let(:ref) { 'master' }

    before do
      allow(view).to receive(:project_commits_path).and_return('/commits/123')
      render partial: template, formats: :html, locals: {
        project: project,
        ref: ref,
        commit: commit,
        is_blob_page: true
      }
    end

    it 'renders the history button' do
      expect(rendered).to have_css('#js-commit-history-link')
    end

    it 'only renders commit details when expanded' do
      toggle_content = rendered_html.find('.gl-hidden.js-toggle-content')

      expect(toggle_content).to have_css('.commit-row-description')
      expect(toggle_content).to have_css('.commit-row-message')
    end
  end
end
