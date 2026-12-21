# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Banzai::CommitRenderer, feature_category: :source_code_management do
  describe '.render', :clean_gitlab_redis_cache do
    it 'renders a commit description and title' do
      user = build(:user)
      project = create(:project, :small_repo)

      expect_next_instance_of(Banzai::ObjectRenderer, user: user, default_project: project) do |renderer|
        described_class::ATTRIBUTES.each do |attr|
          expect(renderer).to receive(:render).with([project.commit], attr).once.and_call_original
        end
      end

      described_class::ATTRIBUTES.each do |attr|
        expect(Banzai::Renderer)
          .to receive(:cacheless_render_field)
          .with(project.commit, attr, { skip_project_check: false })
          .and_call_original
      end

      described_class.render([project.commit], project, user)
    end
  end
end
