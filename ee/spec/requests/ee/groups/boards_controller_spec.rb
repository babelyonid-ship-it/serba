# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::BoardsController, feature_category: :planning_views do
  let_it_be(:group) { create(:group) }
  let_it_be(:user) { create(:user, maintainer_of: group) }

  before do
    sign_in(user)
    stub_licensed_features(multiple_group_issue_boards: true)
  end

  describe 'GET /groups/:group_id/-/boards' do
    let_it_be(:boards) { create_list(:board, 3, resource_parent: group) }

    before_all do
      visit_board(boards[2], Time.current + 1.minute)
      visit_board(boards[0], Time.current + 2.minutes)
      visit_board(boards[1], Time.current + 5.minutes)
    end

    subject(:request) { get group_boards_path(group) }

    context 'when multiple boards are disabled' do
      before do
        stub_licensed_features(multiple_group_issue_boards: false)
      end

      it 'renders first board', :aggregate_failures do
        request

        expect(response.media_type).to eq 'text/html'
        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("data-board-id=\"#{boards[0].id}\"")
      end
    end

    context 'when multiple boards are enabled' do
      it 'redirects to latest visited board' do
        request

        expect(response).to redirect_to(group_board_path(group_id: group, id: boards[1].id))
      end
    end

    context 'when self-hosted with correct license' do
      before do
        stub_licensed_features(multiple_group_issue_boards: false, wip_limits: true)
      end

      it 'pushes wip limits to frontend' do
        request

        expect(response.body).to include('"wipLimits":true')
      end
    end

    context 'on .com', :saas do
      before do
        stub_licensed_features(multiple_group_issue_boards: false)
        enable_namespace_license_check!
      end

      context 'for group with correct plan' do
        before do
          create(:gitlab_subscription, namespace: group, hosted_plan: create(:bronze_plan))
        end

        it 'pushes wip limits to frontend' do
          request

          expect(response.body).to include('"wipLimits":true')
        end
      end

      context 'for group with incorrect or no plan' do
        it 'does not push wip limits to frontend', :aggregate_failures do
          request

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).not_to include('wipLimits')
        end
      end
    end

    def visit_board(board, time)
      create(:board_group_recent_visit, group: group, board: board, user: user, updated_at: time)
    end
  end

  describe 'GET /groups/:group_id/-/boards/:id' do
    let_it_be(:board1) { create(:board, resource_parent: group, name: 'b') }
    let_it_be(:board2) { create(:board, resource_parent: group, name: 'a') }

    context 'when multiple issue boards is enabled' do
      it 'lets user view board1', :aggregate_failures do
        get group_board_path(group, board1)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("data-board-id=\"#{board1.id}\"")
      end

      it 'lets user view board2', :aggregate_failures do
        get group_board_path(group, board2)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("data-board-id=\"#{board2.id}\"")
      end
    end

    context 'when multiple issue boards is disabled' do
      before do
        stub_licensed_features(multiple_group_issue_boards: false)
      end

      it 'let user view the default shown board', :aggregate_failures do
        get group_board_path(group, board2)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("data-board-id=\"#{board2.id}\"")
      end

      it 'renders 404 when group board is not the default' do
        get group_board_path(group, board1)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end
end
