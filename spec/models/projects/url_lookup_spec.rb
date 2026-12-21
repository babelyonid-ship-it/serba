# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::UrlLookup, feature_category: :groups_and_projects do
  describe '.find' do
    subject(:found_project) { described_class.find(url) }

    let_it_be(:project) { create(:project) }

    before do
      stub_config_setting(host: 'gitlab.com')
    end

    context 'when url is internal' do
      let(:url) { "https://#{Gitlab.config.gitlab.host}/#{path}" }

      context 'when path is recognised as a project path' do
        let(:path) { project.full_path }

        it { is_expected.to eq(project) }

        it 'returns nil if the path detection throws an error', :aggregate_failures do
          expect(Rails.application.routes).to receive(:recognize_path).with(url)
            .and_raise(ActionController::RoutingError, 'test')

          expect { found_project }.not_to raise_error
          expect(found_project).to be_nil
        end
      end

      context 'when path is not a project path' do
        let(:path) { 'probably/missing.git' }

        it { is_expected.to be_nil }
      end

      context 'when path is a route without a namespace and project' do
        let(:path) { 'help' }

        it { is_expected.to be_nil }
      end
    end

    context 'when url is external' do
      let(:url) { "https://foo.com/bar/baz.git" }

      it { is_expected.to be_nil }
    end
  end
end
