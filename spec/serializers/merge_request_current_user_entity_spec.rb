# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestCurrentUserEntity, feature_category: :code_review_workflow do
  let(:namespace) { build_stubbed(:user_namespace) }
  let(:user) { build_stubbed(:user, namespace: namespace) }
  let(:project) { build_stubbed(:project) }
  let(:request) { EntityRequest.new(project: project, current_user: user) }

  let(:entity) do
    described_class.new(user, request: request)
  end

  context 'as json' do
    subject { entity.as_json }

    it 'exposes needed attributes' do
      expect(subject).to include(:can_fork, :can_create_merge_request, :fork_path)
    end

    context 'when the user can fork and create merge requests' do
      before do
        stub_ability(user, project, fork_project: true, create_merge_request_in: true)
      end

      it { is_expected.to include(can_fork: true, can_create_merge_request: true) }
    end

    context 'when the user cannot fork or create merge requests' do
      before do
        stub_ability(user, project, fork_project: false, create_merge_request_in: false)
      end

      it { is_expected.to include(can_fork: false, can_create_merge_request: false) }
    end
  end
end
