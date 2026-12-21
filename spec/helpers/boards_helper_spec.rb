# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BoardsHelper, feature_category: :planning_views do
  let_it_be(:user) { create(:user) }

  let(:base_group) { build_stubbed(:group, path: 'base') }
  let(:project) { build_stubbed(:project, group: base_group) }
  let(:project_board) { build_stubbed(:board, project: project) }
  let(:group_board) { build_stubbed(:board, group: base_group) }

  describe '#board_base_url' do
    context 'when group board' do
      it 'generates the correct url' do
        assign(:board, group_board)
        assign(:group, base_group)

        expect(helper.board_base_url).to eq "http://test.host/groups/#{base_group.full_path}/-/boards"
      end
    end

    context 'when project board' do
      it 'generates the correct url' do
        assign(:board, project_board)
        assign(:project, project)

        expect(helper.board_base_url).to eq "/#{project.full_path}/-/boards"
      end
    end
  end

  describe '#current_board_namespace' do
    context 'when group board' do
      it 'returns the correct namespace' do
        assign(:board, group_board)
        assign(:group, base_group)

        expect(helper.current_board_namespace).to be(base_group)
      end
    end

    context 'with project under group' do
      context 'when project board' do
        it 'returns the correct namespace' do
          assign(:project, project)
          assign(:board, project_board)

          expect(helper.current_board_namespace).to be(project.parent)
        end
      end
    end

    context 'with project under user namespace' do
      let(:project_under_user) { build_stubbed(:project, namespace: user.namespace) }

      context 'when project board' do
        let(:project_board) { build_stubbed(:board, project: project_under_user) }

        it 'returns the correct namespace' do
          assign(:project, project_under_user)
          assign(:board, project_board)

          expect(helper.current_board_namespace).to be(user.namespace)
        end
      end
    end
  end

  describe '#board_data' do
    context 'with project_board' do
      before do
        assign(:project, project)
        assign(:board, project_board)

        allow(helper).to receive(:current_user) { user }
        allow(helper).to receive(:can?).with(user, :create_non_backlog_issues, project_board).and_return(true)
        allow(helper).to receive(:can?).with(user, :admin_issue, project_board).and_return(true)
        allow(helper).to receive(:can?).with(user, :admin_issue_board_list, project).and_return(false)
        allow(helper).to receive(:can?).with(user, :admin_issue_board, project).and_return(false)
        allow(helper).to receive(:can?).with(user, :create_label, project).and_return(false)
      end

      it 'returns board type as parent' do
        expect(helper.board_data[:parent]).to eq('project')
      end

      it 'returns can_update for user permissions on the board' do
        expect(helper.board_data[:can_update]).to eq('true')
      end

      it 'returns required label endpoints' do
        expect(helper.board_data[:labels_manage_path]).to eq("/#{project.full_path}/-/labels")
      end

      it 'returns the work item data the board reads' do
        expect(helper.board_data[:wi]).to eq(
          group_path: base_group.full_path,
          can_create_label: 'false',
          report_abuse_path: add_category_abuse_reports_path,
          issues_list_path: project_issues_path(project)
        )
      end

      context 'when the project is in a personal namespace' do
        let(:project) { build_stubbed(:project, namespace: user.namespace) }

        it 'returns no group path' do
          expect(helper.board_data[:wi][:group_path]).to be_nil
        end
      end

      context 'with can_admin_list' do
        it 'returns can_admin_list as false by default' do
          expect(helper.board_data[:can_admin_list]).to eq('false')
        end

        it 'returns can_admin_list as true when user can admin the board lists' do
          allow(helper).to receive(:can?).with(user, :admin_issue_board_list, project).and_return(true)

          expect(helper.board_data[:can_admin_list]).to eq('true')
        end
      end

      context 'with can_admin_board' do
        it 'returns can_admin_board as false by default' do
          expect(helper.board_data[:can_admin_board]).to eq('false')
        end

        it 'returns can_admin_board as true when user can admin the board' do
          allow(helper).to receive(:can?).with(user, :admin_issue_board, project).and_return(true)

          expect(helper.board_data[:can_admin_board]).to eq('true')
        end
      end
    end

    context 'with group board' do
      before do
        assign(:group, base_group)
        assign(:board, group_board)

        allow(helper).to receive(:current_user) { user }
        allow(helper).to receive(:can?).with(user, :create_non_backlog_issues, group_board).and_return(true)
        allow(helper).to receive(:can?).with(user, :admin_issue, group_board).and_return(true)
        allow(helper).to receive(:can?).with(user, :admin_issue_board_list, base_group).and_return(false)
        allow(helper).to receive(:can?).with(user, :admin_issue_board, base_group).and_return(false)
        allow(helper).to receive(:can?).with(user, :create_label, base_group).and_return(false)
      end

      it 'returns required label endpoints' do
        expect(helper.board_data[:labels_manage_path]).to eq("/groups/#{base_group.full_path}/-/labels")
      end

      it 'returns the work item data the board reads' do
        expect(helper.board_data[:wi]).to eq(
          group_path: base_group.full_path,
          can_create_label: 'false',
          report_abuse_path: add_category_abuse_reports_path,
          issues_list_path: issues_group_path(base_group)
        )
      end

      context 'with can_admin_list' do
        it 'returns can_admin_list as false by default' do
          expect(helper.board_data[:can_admin_list]).to eq('false')
        end

        it 'returns can_admin_list as true when user can admin the board lists' do
          allow(helper).to receive(:can?).with(user, :admin_issue_board_list, base_group).and_return(true)

          expect(helper.board_data[:can_admin_list]).to eq('true')
        end
      end
    end
  end
end
