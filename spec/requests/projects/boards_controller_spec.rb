# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::BoardsController, feature_category: :planning_views do
  let_it_be(:project) { create(:project) }
  let_it_be(:user)    { create(:user, maintainer_of: project) }

  before do
    sign_in(user)
  end

  describe 'GET /:namespace/:project/-/boards' do
    it 'creates a new project board when project does not have one' do
      expect { list_boards }.to change { project.boards.count }.by(1)
    end

    it_behaves_like 'default board creation allowed on GET'

    it 'renders the boards page', :aggregate_failures do
      list_boards

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.media_type).to eq 'text/html'
      expect(response.body).to have_css('#js-issuable-board-app')
    end

    context 'when there are recently visited boards' do
      let_it_be(:boards) { create_list(:board, 3, resource_parent: project) }

      before_all do
        visit_board(boards[2], Time.current + 1.minute)
        visit_board(boards[0], Time.current + 2.minutes)
        visit_board(boards[1], Time.current + 5.minutes)
      end

      it 'redirects to latest visited board' do
        list_boards

        expect(response).to redirect_to(project_board_path(project, boards[1]))
      end

      def visit_board(board, time)
        create(:board_project_recent_visit, project: project, board: board, user: user, updated_at: time)
      end
    end

    context 'with unauthorized user' do
      before do
        stub_ability(user, project, read_issue_board: false)
      end

      it 'returns a not found 404 response', :aggregate_failures do
        list_boards

        expect(response).to have_gitlab_http_status(:not_found)
        expect(response.media_type).to eq 'text/html'
      end
    end

    context 'when user is signed out' do
      let(:project) { create(:project, :public) }

      it 'renders the boards page', :aggregate_failures do
        sign_out(user)

        board = create(:board, project: project)
        create(:board_project_recent_visit, project: board.project, board: board, user: user)

        list_boards

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.media_type).to eq 'text/html'
        expect(response.body).to have_css('#js-issuable-board-app')
      end
    end

    context 'when issues are disabled' do
      let_it_be(:project) { create(:project, :public, :issues_disabled) }

      it 'returns a not found 404 response' do
        list_boards

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'unauthorized when external service denies access' do
      subject { list_boards }
    end

    def list_boards
      get project_boards_path(project)
    end
  end

  describe 'GET /:namespace/:project/-/boards/:id' do
    let_it_be(:board) { create(:board, project: project) }

    it_behaves_like 'recent board visit allowed on GET'

    context 'when format is HTML' do
      it 'renders the board page', :aggregate_failures do
        expect { read_board board: board }.to change { BoardProjectRecentVisit.count }.by(1)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.media_type).to eq 'text/html'
        expect(response.body).to have_css('#js-issuable-board-app')
      end

      context 'with unauthorized user' do
        before do
          stub_ability(user, project, read_issue_board: false)
        end

        it 'returns a not found 404 response', :aggregate_failures do
          read_board board: board

          expect(response).to have_gitlab_http_status(:not_found)
          expect(response.media_type).to eq 'text/html'
        end
      end

      context 'when user is signed out' do
        let(:public_board) { create(:board, project: create(:project, :public)) }

        it 'does not save visit', :aggregate_failures do
          sign_out(user)

          expect { read_board board: public_board }.to not_change(BoardProjectRecentVisit, :count)

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.media_type).to eq 'text/html'
          expect(response.body).to have_css('#js-issuable-board-app')
        end
      end
    end

    context 'when board does not belong to project' do
      it 'returns a not found 404 response' do
        another_board = create(:board)

        get project_board_path(project, another_board)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    def read_board(board:)
      get project_board_path(board.project, board)
    end
  end
end
