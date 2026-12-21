# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Boards::DestroyService, feature_category: :planning_views do
  context 'with epic board' do
    let_it_be(:parent) { create(:group) }

    let(:boards) { parent.epic_boards }
    let(:board_factory) { :epic_board }

    it_behaves_like 'board destroy service'
  end
end
