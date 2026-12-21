# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BaseDoorkeeperController, feature_category: :system_access do
  let_it_be(:project) { create(:project, :private) }
  let_it_be(:member) { create(:user, developer_of: project) }
  let_it_be(:non_member) { create(:user) }

  let(:controller) { described_class.new }

  describe '#can?' do
    it 'allows a user who has the permission' do
      expect(controller.can?(member, :read_project, project)).to be(true)
    end

    it 'denies a user who lacks the permission' do
      expect(controller.can?(non_member, :read_project, project)).to be(false)
    end

    it 'checks global permissions when no subject is given', :aggregate_failures do
      expect(controller.can?(member, :log_in)).to be(true)
      expect(controller.can?(build_stubbed(:user, state: 'blocked'), :log_in)).to be(false)
    end
  end

  it 'exposes #can? to views' do
    expect(controller).to receive(:can?).with(non_member, :read_project, project).and_call_original

    expect(controller.view_context.can?(non_member, :read_project, project)).to be(false)
  end
end
