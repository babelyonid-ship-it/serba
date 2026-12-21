# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::BoardsController, feature_category: :planning_views do
  let_it_be(:group) { create(:group) }
  let_it_be(:user)  { create(:user, maintainer_of: group) }

  before do
    sign_in(user)
  end

  describe 'GET /groups/:group_id/-/boards' do
    it 'creates a new board when group does not have one' do
      expect { list_boards }.to change { group.boards.count }.by(1)
    end

    it_behaves_like 'default board creation allowed on GET'

    context 'when format is HTML' do
      it 'renders the boards page', :aggregate_failures do
        list_boards

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css('#js-issuable-board-app')
        expect(response.media_type).to eq 'text/html'
      end

      context 'with unauthorized user' do
        before do
          stub_ability(user, group, read_issue_board: false)
        end

        it 'returns a not found 404 response' do
          list_boards

          expect(response).to have_gitlab_http_status(:not_found)
          expect(response.media_type).to eq 'text/html'
        end
      end

      context 'when user is signed out' do
        let(:group) { create(:group, :public) }

        it 'renders the boards page', :aggregate_failures do
          sign_out(user)

          board = create(:board, group: group)
          create(:board_group_recent_visit, group: board.group, board: board, user: user)

          list_boards

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css('#js-issuable-board-app')
          expect(response.media_type).to eq 'text/html'
        end
      end
    end

    it_behaves_like 'disabled when using an external authorization service' do
      subject { list_boards }
    end

    def list_boards
      get group_boards_path(group)
    end
  end

  describe 'GET /groups/:group_id/-/boards/:id' do
    let_it_be(:board) { create(:board, group: group) }

    it_behaves_like 'recent board visit allowed on GET'

    context 'when format is HTML' do
      it 'renders the board page', :aggregate_failures do
        expect { read_board board: board }.to change { BoardGroupRecentVisit.count }.by(1)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css('#js-issuable-board-app')
        expect(response.media_type).to eq 'text/html'
      end

      context 'with unauthorized user' do
        before do
          stub_ability(user, group, read_issue_board: false)
        end

        it 'returns a not found 404 response' do
          read_board board: board

          expect(response).to have_gitlab_http_status(:not_found)
          expect(response.media_type).to eq 'text/html'
        end
      end

      context 'when user is signed out' do
        let(:public_board) { create(:board, group: create(:group, :public)) }

        it 'does not save visit', :aggregate_failures do
          sign_out(user)

          expect { read_board board: public_board }.to not_change(BoardGroupRecentVisit, :count)

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css('#js-issuable-board-app')
          expect(response.media_type).to eq 'text/html'
        end
      end
    end

    context 'when board does not belong to group' do
      it 'returns a not found 404 response' do
        another_board = create(:board)

        get group_board_path(group, another_board)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'disabled when using an external authorization service' do
      subject { read_board board: board }
    end

    def read_board(board:)
      get group_board_path(board.group, board)
    end
  end
end
