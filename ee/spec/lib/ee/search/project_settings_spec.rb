# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::ProjectSettings, feature_category: :global_search do
  let_it_be(:project) { build_stubbed(:project) }

  subject(:project_settings) { described_class.new(project) }

  describe '#merge_request_settings' do
    let(:duo_code_review_text) { s_("DuoCodeReview|GitLab Duo Code Review") }

    before do
      allow(::Gitlab::Duo::CodeReview).to receive(:automatic_review_available?).with(project)
        .and_return(automatic_review_available)
    end

    context 'when automatic review is available' do
      let(:automatic_review_available) { true }

      it 'includes the Duo Code Review settings' do
        setting = project_settings.merge_request_settings.find { |s| s[:text] == duo_code_review_text }

        expect(setting[:href]).to eq(
          Rails.application.routes.url_helpers.project_settings_merge_requests_path(
            project, anchor: 'merge-request-duo-code-review-settings'
          )
        )
      end
    end

    context 'when automatic review is not available' do
      let(:automatic_review_available) { false }

      it 'excludes the Duo Code Review settings' do
        expect(project_settings.merge_request_settings.pluck(:text)).not_to include(duo_code_review_text)
      end
    end
  end
end
