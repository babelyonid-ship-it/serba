# frozen_string_literal: true

require 'spec_helper'

RSpec.describe CommitPresenter, feature_category: :source_code_management do
  let_it_be(:user) { build_stubbed(:user) }
  let_it_be(:project) { create(:project, :small_repo) }

  let(:commit) { project.commit }
  let(:presenter) { described_class.new(commit, current_user: user) }

  describe '#web_path' do
    it { expect(presenter.web_path).to eq("/#{project.full_path}/-/commit/#{commit.sha}") }
  end

  describe '#detailed_status_for' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:pipeline) { create(:ci_pipeline, :success, project: project, sha: project.commit.sha, ref: 'ref') }

    subject { presenter.detailed_status_for('ref')&.text }

    where(:read_commit_status, :read_pipeline, :expected_result) do
      true  | true  | 'Passed'
      true  | false | nil
      false | true  | nil
      false | false | nil
    end

    with_them do
      before do
        stub_ability(user, project, read_commit_status: read_commit_status)
        stub_ability(user, pipeline, read_pipeline: read_pipeline)
      end

      it { is_expected.to eq expected_result }
    end
  end

  describe '#status_for' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:pipeline) { create(:ci_pipeline, :success, project: project, sha: project.commit.sha) }

    subject { presenter.status_for }

    where(:read_commit_status, :read_pipeline, :expected_result) do
      true  | true  | 'success'
      true  | false | nil
      false | true  | nil
      false | false | nil
    end

    with_them do
      before do
        stub_ability(user, project, read_commit_status: read_commit_status)
        stub_ability(user, pipeline, read_pipeline: read_pipeline)
      end

      it { is_expected.to eq expected_result }
    end
  end

  describe '#any_pipelines?' do
    subject(:any_pipelines) { presenter.any_pipelines? }

    context 'when user can read pipeline' do
      before do
        stub_ability(user, project, read_pipeline: true)
      end

      it 'returns if there are any pipelines for commit' do
        expect(commit).to receive_message_chain(:pipelines, :any?).and_return(true)

        expect(any_pipelines).to be(true)
      end
    end

    context 'when user can not read pipeline' do
      it 'is false' do
        is_expected.to be(false)
      end
    end
  end

  describe '#signature_html' do
    let(:signature) { 'signature' }

    before do
      allow(commit).to receive(:has_signature?).and_return(true)
      allow(ApplicationController.renderer).to receive(:render).and_return(signature)
    end

    it 'renders html for displaying signature' do
      expect(presenter.signature_html).to eq(signature)
      expect(commit).to have_received(:has_signature?).once
    end
  end

  describe '#tags_for_display' do
    subject(:tags) { presenter.tags_for_display }

    let(:stubbed_tags) { %w[refs/tags/v1.0 refs/tags/v1.1] }

    it 'removes the refs prefix from tags' do
      allow(commit).to receive(:referenced_by).and_return(stubbed_tags)
      expect(tags).to eq(%w[v1.0 v1.1])
    end
  end
end
