# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Bridge::Play, feature_category: :continuous_integration do
  let_it_be(:project) { create(:project) }
  let_it_be(:downstream_project) { create(:project, :small_repo) }
  let_it_be(:pipeline) { create(:ci_pipeline, project: project) }
  let_it_be(:bridge) { create(:ci_bridge, :manual, pipeline: pipeline, downstream: downstream_project) }

  let(:core_status) { Gitlab::Ci::Status::Core.new(bridge, user) }

  subject(:status) { described_class.new(core_status) }

  describe '#has_action?' do
    context 'when the user is a developer on both projects' do
      let_it_be(:user) { create(:user, developer_of: [project, downstream_project]) }

      it { is_expected.to have_action }
    end

    context 'when the user is a developer on the upstream project only' do
      let_it_be(:user) { create(:user, developer_of: project) }

      it { is_expected.not_to have_action }
    end

    context 'when the user is not a member' do
      let_it_be(:user) { create(:user) }

      it { is_expected.not_to have_action }
    end
  end

  describe '.matches?' do
    let(:user) { build_stubbed(:user) }

    it 'matches a playable bridge' do
      expect(described_class.matches?(bridge, user)).to be(true)
    end

    it 'does not match a bridge that cannot be played' do
      expect(described_class.matches?(create(:ci_bridge, :success, pipeline: pipeline), user)).to be(false)
    end
  end
end
