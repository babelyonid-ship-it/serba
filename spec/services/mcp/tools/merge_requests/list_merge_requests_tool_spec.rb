# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::MergeRequests::ListMergeRequestsTool, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:other_user) { create(:user) }
  let_it_be(:project) { create(:project, :public) }
  let_it_be(:milestone) { create(:milestone, project: project, title: 'v1') }
  let_it_be(:label) { create(:label, project: project, title: 'bug') }

  let_it_be(:mr_by_user) do
    create(:merge_request, source_project: project, target_project: project, source_branch: 'feature-a',
      author: user, milestone: milestone, labels: [label])
  end

  let_it_be(:mr_by_other) do
    create(:merge_request, :closed, source_project: project, target_project: project, source_branch: 'feature-b',
      author: other_user)
  end

  let(:current_user) { user }
  let(:params) { { project_id: project.id.to_s } }
  let(:tool) { described_class.new(current_user: current_user, params: params, access_token: nil) }

  def result_iids(result)
    result[:structuredContent]['nodes'].map { |node| node['iid'] }
  end

  before_all do
    project.add_developer(user)
  end

  describe 'versioning' do
    it 'registers version 0.1.0' do
      expect(tool.version).to eq('0.1.0')
    end

    it 'does not set an explicit operation name when a parent is given' do
      expect(tool.operation_name).to be_nil
    end

    it 'uses the parent list query when a parent is given' do
      expect(tool.graphql_operation).to eq(described_class::LIST_QUERY)
    end

    context 'when a scope is provided without a parent' do
      let(:params) { { scope: 'review_requested' } }

      it 'uses the currentUser query' do
        expect(tool.graphql_operation).to eq(described_class::CURRENT_USER_QUERY)
      end
    end
  end

  describe '#governed_containers' do
    it 'returns the resolved parent record when a parent is given' do
      expect(tool.governed_containers).to contain_exactly(project)
    end

    context 'when a scope is provided without a parent' do
      let(:params) { { scope: 'review_requested' } }

      it 'returns an empty array' do
        expect(tool.governed_containers).to be_empty
      end
    end
  end

  describe '#build_variables' do
    it 'resolves the project and applies the default page size', :aggregate_failures do
      variables = tool.build_variables

      expect(variables[:fullPath]).to eq(project.full_path)
      expect(variables[:first]).to eq(20)
    end

    it 'omits filters that are not provided', :aggregate_failures do
      variables = tool.build_variables

      expect(variables).not_to have_key(:authorUsername)
      expect(variables).not_to have_key(:labelName)
      expect(variables).not_to have_key(:after)
    end

    context 'with filters and pagination' do
      let(:params) do
        super().merge(
          author_username: 'alice',
          reviewer_username: 'bob',
          state: 'opened',
          milestone: 'v1',
          labels: 'bug, urgent ,',
          search: 'dark mode',
          first: 25,
          after: 'cursor1'
        )
      end

      it 'maps them to GraphQL variables', :aggregate_failures do
        variables = tool.build_variables

        expect(variables[:authorUsername]).to eq('alice')
        expect(variables[:reviewerUsername]).to eq('bob')
        expect(variables[:state]).to eq('opened')
        expect(variables[:milestoneTitle]).to eq('v1')
        expect(variables[:labelName]).to eq(%w[bug urgent])
        expect(variables[:search]).to eq('dark mode')
        expect(variables[:first]).to eq(25)
        expect(variables[:after]).to eq('cursor1')
      end
    end

    context 'with a reviewer wildcard' do
      let(:params) { super().merge(reviewer_wildcard_id: 'NONE') }

      it 'passes it through as the reviewerWildcardId variable' do
        expect(tool.build_variables[:reviewerWildcardId]).to eq('NONE')
      end
    end

    it 'omits reviewerWildcardId when not provided' do
      expect(tool.build_variables).not_to have_key(:reviewerWildcardId)
    end

    describe 'scope emulation' do
      context 'when scope is created_by_me' do
        let(:params) { super().merge(scope: 'created_by_me') }

        it 'filters by the current user as author' do
          expect(tool.build_variables[:authorUsername]).to eq(user.username)
        end
      end

      context 'when scope is assigned_to_me' do
        let(:params) { super().merge(scope: 'assigned_to_me') }

        it 'filters by the current user as assignee' do
          expect(tool.build_variables[:assigneeUsername]).to eq(user.username)
        end
      end

      context 'when scope is review_requested' do
        let(:params) { super().merge(scope: 'review_requested') }

        it 'filters by the current user as reviewer' do
          expect(tool.build_variables[:reviewerUsername]).to eq(user.username)
        end
      end

      context 'when no scope is provided' do
        it 'does not add author or assignee filters', :aggregate_failures do
          variables = tool.build_variables

          expect(variables).not_to have_key(:authorUsername)
          expect(variables).not_to have_key(:assigneeUsername)
        end
      end

      context 'when an explicit username is given alongside scope' do
        let(:params) { super().merge(scope: 'created_by_me', author_username: 'explicit') }

        it 'lets the explicit username win' do
          expect(tool.build_variables[:authorUsername]).to eq('explicit')
        end
      end

      context 'when scope targets a different field than the explicit username' do
        let(:params) { super().merge(scope: 'assigned_to_me', author_username: 'explicit') }

        it 'applies both, since precedence is per field', :aggregate_failures do
          variables = tool.build_variables

          expect(variables[:authorUsername]).to eq('explicit')
          expect(variables[:assigneeUsername]).to eq(user.username)
        end
      end
    end

    describe 'parent identification' do
      context 'when no parent is provided' do
        let(:params) { {} }

        it 'raises an ArgumentError' do
          expect { tool.build_variables }.to raise_error(
            ArgumentError,
            /Provide exactly one of: url, project_id, or group_id\. To list your own merge requests across all/
          )
        end
      end

      context 'with a scope and no parent' do
        using RSpec::Parameterized::TableSyntax

        describe 'variables mapping' do
          where(:scope, :expected_vars) do
            'created_by_me'    | { authored: true, assigned: false, reviewRequested: false }
            'assigned_to_me'   | { authored: false, assigned: true, reviewRequested: false }
            'review_requested' | { authored: false, assigned: false, reviewRequested: true }
          end

          with_them do
            let(:params) { { scope: scope } }

            it 'sets the scope boolean and omits fullPath and isProject', :aggregate_failures do
              variables = tool.build_variables

              expect(variables).to include(expected_vars)
              expect(variables).not_to have_key(:fullPath)
              expect(variables).not_to have_key(:isProject)
            end
          end
        end

        describe 'own-role filter rejection' do
          where(:scope, :own_filter) do
            'created_by_me'    | :author_username
            'assigned_to_me'   | :assignee_username
            'review_requested' | :reviewer_username
          end

          with_them do
            let(:params) { { scope: scope, own_filter => 'someone' } }

            it 'raises an ArgumentError when the scope own filter is provided' do
              expect { tool.build_variables }.to raise_error(
                ArgumentError,
                /#{own_filter} cannot be combined with scope #{scope} unless url, project_id, or group_id is given/
              )
            end
          end
        end
      end

      context 'when both url and project_id are provided' do
        let(:params) { { url: project.web_url, project_id: project.id.to_s } }

        it 'raises an ArgumentError rather than silently picking one' do
          expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
        end
      end

      context 'when both project_id and group_id are provided' do
        let_it_be(:group) { create(:group) }

        let(:params) { { project_id: project.id.to_s, group_id: group.id.to_s } }

        it 'raises an ArgumentError rather than silently picking one' do
          expect { tool.build_variables }.to raise_error(ArgumentError, /Provide exactly one of/)
        end
      end

      context 'with a project URL' do
        let(:params) { { url: project.web_url } }

        it 'resolves the project and sets isProject', :aggregate_failures do
          variables = tool.build_variables

          expect(variables[:fullPath]).to eq(project.full_path)
          expect(variables[:isProject]).to be(true)
        end
      end

      context 'with a project full path' do
        let(:params) { { project_id: project.full_path } }

        it 'resolves the project from the path' do
          expect(tool.build_variables[:fullPath]).to eq(project.full_path)
        end
      end

      context 'with a group id' do
        let_it_be(:group) { create(:group) }

        let(:params) { { group_id: group.id.to_s } }

        it 'resolves the group and sets isProject to false', :aggregate_failures do
          variables = tool.build_variables

          expect(variables[:fullPath]).to eq(group.full_path)
          expect(variables[:isProject]).to be(false)
        end
      end

      context 'with a group URL' do
        let_it_be(:group) { create(:group) }

        let(:params) { { url: group.web_url } }

        it 'resolves the group from the URL' do
          expect(tool.build_variables[:fullPath]).to eq(group.full_path)
        end
      end

      context 'with a group full path' do
        let_it_be(:group) { create(:group) }

        let(:params) { { group_id: group.full_path } }

        it 'resolves the group from the path' do
          expect(tool.build_variables[:fullPath]).to eq(group.full_path)
        end
      end
    end
  end

  describe 'integration' do
    it 'executes the query as the current user with the resolved variables' do
      allow(GitlabSchema).to receive(:execute).and_call_original

      tool.execute

      expect(GitlabSchema).to have_received(:execute).with(
        anything,
        variables: hash_including(fullPath: project.full_path),
        context: hash_including(current_user: user)
      )
    end

    it 'returns the merge requests connection shaped for agent consumption', :aggregate_failures do
      result = tool.execute

      expect(result[:isError]).to be(false)
      expect(result[:content].first[:type]).to eq('text')
      expect(result[:structuredContent]).to have_key('pageInfo')
      expect(result[:structuredContent]).to have_key('nodes')
      expect(result_iids(result)).to contain_exactly(mr_by_user.iid.to_s, mr_by_other.iid.to_s)
    end

    it 'does not return an unbounded total count' do
      expect(tool.execute[:structuredContent]).not_to have_key('count')
    end

    it 'returns reviewers, labels, draft status and timestamps on each row', :aggregate_failures do
      node = tool.execute[:structuredContent]['nodes'].find { |n| n['iid'] == mr_by_user.iid.to_s }

      expect(node['labels']).to contain_exactly('bug')
      expect(node['reviewers']['nodes']).to eq([])
      expect(node['draft']).to be(false)
      expect(node['createdAt']).to be_present
      expect(node['updatedAt']).to be_present
    end

    describe 'reviewer filtering' do
      let(:reviewer) { create(:user) }
      let(:reviewed_mr) do
        create(:merge_request, source_project: project, target_project: project, source_branch: 'feature-r',
          reviewers: [reviewer])
      end

      before do
        reviewed_mr
      end

      it 'returns the reviewers of a merge request', :aggregate_failures do
        node = tool.execute[:structuredContent]['nodes'].find { |n| n['iid'] == reviewed_mr.iid.to_s }

        expect(node['reviewers']['nodes'].pluck('username')).to contain_exactly(reviewer.username)
      end

      context 'when filtering by reviewer_username' do
        let(:params) { super().merge(reviewer_username: reviewer.username) }

        it 'returns only merge requests with that reviewer' do
          expect(result_iids(tool.execute)).to contain_exactly(reviewed_mr.iid.to_s)
        end
      end

      context 'when filtering by reviewer_wildcard_id NONE' do
        let(:params) { super().merge(reviewer_wildcard_id: 'NONE') }

        it 'returns only merge requests without reviewers' do
          expect(result_iids(tool.execute)).to contain_exactly(mr_by_user.iid.to_s, mr_by_other.iid.to_s)
        end
      end

      context 'when filtering by reviewer_wildcard_id ANY' do
        let(:params) { super().merge(reviewer_wildcard_id: 'ANY') }

        it 'returns only merge requests with at least one reviewer' do
          expect(result_iids(tool.execute)).to contain_exactly(reviewed_mr.iid.to_s)
        end
      end
    end

    describe 'filtering' do
      context 'when filtering by author_username' do
        let(:params) { super().merge(author_username: user.username) }

        it 'returns only the matching merge requests' do
          expect(result_iids(tool.execute)).to contain_exactly(mr_by_user.iid.to_s)
        end
      end

      context 'when filtering by state' do
        let(:params) { super().merge(state: 'closed') }

        it 'returns only merge requests in that state' do
          expect(result_iids(tool.execute)).to contain_exactly(mr_by_other.iid.to_s)
        end
      end

      context 'when filtering by labels' do
        let(:params) { super().merge(labels: label.title) }

        it 'returns only labelled merge requests' do
          expect(result_iids(tool.execute)).to contain_exactly(mr_by_user.iid.to_s)
        end
      end

      context 'when filtering by several labels' do
        let_it_be(:second_label) { create(:label, project: project, title: 'urgent') }

        let(:params) { super().merge(labels: " #{label.title}, #{second_label.title} ,") }

        it 'requires all of them, ignoring whitespace and empty entries' do
          expect(result_iids(tool.execute)).to be_empty
        end

        context 'when a merge request carries both' do
          let_it_be(:both_labels_mr) do
            create(:merge_request, source_project: project, target_project: project,
              source_branch: 'feature-c', labels: [label, second_label])
          end

          it 'returns it' do
            expect(result_iids(tool.execute)).to contain_exactly(both_labels_mr.iid.to_s)
          end
        end
      end

      context 'when filtering by milestone' do
        let(:params) { super().merge(milestone: milestone.title) }

        it 'returns only merge requests in that milestone' do
          expect(result_iids(tool.execute)).to contain_exactly(mr_by_user.iid.to_s)
        end
      end
    end

    describe 'authorization' do
      let_it_be(:non_member) { create(:user) }
      let_it_be(:private_project) { create(:project, :private) }
      let_it_be(:private_mr) do
        create(:merge_request, source_project: private_project, target_project: private_project)
      end

      let(:params) { { project_id: private_project.id.to_s } }

      context 'when the caller is not a member' do
        let(:tool) { described_class.new(current_user: non_member, params: params, access_token: nil) }

        it 'raises the same message as for a missing project, preventing enumeration' do
          expect { tool.execute }
            .to raise_error(Mcp::Tools::Concerns::ResourceFinder::ResourceForbiddenError, /not found or inaccessible/)
        end
      end

      context 'when the caller is a member' do
        before_all do
          private_project.add_developer(user)
        end

        it 'returns its merge requests' do
          expect(result_iids(tool.execute)).to contain_exactly(private_mr.iid.to_s)
        end
      end

      context 'when the project does not exist' do
        let(:params) { { project_id: non_existing_record_id.to_s } }

        it 'raises before executing GraphQL' do
          expect { tool.execute }
            .to raise_error(Mcp::Tools::Concerns::ResourceFinder::ResourceNotFoundError, /not found or inaccessible/)
        end
      end
    end

    describe 'group scope' do
      let_it_be(:group) { create(:group) }
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:group_project) { create(:project, :public, group: group) }
      let_it_be(:subgroup_project) { create(:project, :public, group: subgroup) }

      let_it_be(:group_mr) do
        create(:merge_request, source_project: group_project, target_project: group_project,
          source_branch: 'group-feature')
      end

      let_it_be(:subgroup_mr) do
        create(:merge_request, source_project: subgroup_project, target_project: subgroup_project,
          source_branch: 'subgroup-feature')
      end

      let(:params) { { group_id: group.id.to_s } }

      it 'includes merge requests from subgroups, without exposing include_subgroups as a parameter' do
        expect(result_iids(tool.execute)).to contain_exactly(group_mr.iid.to_s, subgroup_mr.iid.to_s)
      end

      it 'includes the owning project of each merge request, so results can chain into get_merge_request' do
        nodes = tool.execute[:structuredContent]['nodes']
        projects_returned = nodes.map { |node| node['project']['fullPath'] }

        expect(projects_returned).to contain_exactly(group_project.full_path, subgroup_project.full_path)
      end

      describe 'authorization' do
        let_it_be(:non_member) { create(:user) }
        let_it_be(:private_group) { create(:group, :private) }
        let_it_be(:private_group_project) { create(:project, :private, group: private_group) }
        let_it_be(:private_group_mr) do
          create(:merge_request, source_project: private_group_project, target_project: private_group_project)
        end

        let(:params) { { group_id: private_group.id.to_s } }

        context 'when the caller is not a member' do
          let(:tool) { described_class.new(current_user: non_member, params: params, access_token: nil) }

          it 'raises the same message as for a missing group, preventing enumeration' do
            expect { tool.execute }
              .to raise_error(Mcp::Tools::Concerns::ResourceFinder::ResourceForbiddenError, /not found or inaccessible/)
          end
        end

        context 'when the caller is a member' do
          before_all do
            private_group.add_developer(user)
          end

          it 'returns its merge requests' do
            expect(result_iids(tool.execute)).to contain_exactly(private_group_mr.iid.to_s)
          end
        end
      end

      context 'when the group does not exist' do
        let(:params) { { group_id: non_existing_record_id.to_s } }

        it 'raises before executing GraphQL' do
          expect { tool.execute }
            .to raise_error(Mcp::Tools::Concerns::ResourceFinder::ResourceNotFoundError, /not found or inaccessible/)
        end
      end

      context 'when the group resolves but the query returns no data' do
        before do
          allow(GitlabSchema).to receive(:execute).and_return({ 'data' => { 'group' => nil } })
        end

        it 'returns a group-not-found error', :aggregate_failures do
          result = tool.execute

          expect(result[:isError]).to be(true)
          expect(result[:reason]).to eq(:not_found)
          expect(result[:content].first[:text]).to include('Group not found')
        end
      end
    end

    context 'when GraphQL returns errors' do
      before do
        allow(GitlabSchema).to receive(:execute).and_return({ 'errors' => [{ 'message' => 'Boom' }] })
      end

      it 'surfaces the error message', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Boom')
      end
    end

    context 'when the project resolves but the query returns no data' do
      before do
        allow(GitlabSchema).to receive(:execute).and_return({ 'data' => { 'project' => nil } })
      end

      it 'returns a project-not-found error', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Project not found')
      end
    end

    describe 'currentUser scope without a parent' do
      let_it_be_with_reload(:scope_user) { create(:user) }
      let_it_be(:first_project) { create(:project, :public) }
      let_it_be(:second_project) { create(:project, :public) }
      let_it_be(:private_project) { create(:project, :private) }

      let_it_be(:authored_mr_in_first) do
        create(:merge_request, source_project: first_project, target_project: first_project,
          source_branch: 'authored-first', author: scope_user)
      end

      let_it_be(:authored_mr_in_second) do
        create(:merge_request, source_project: second_project, target_project: second_project,
          source_branch: 'authored-second', author: scope_user)
      end

      let_it_be(:assigned_mr_in_first) do
        create(:merge_request, source_project: first_project, target_project: first_project,
          source_branch: 'assigned-first', assignees: [scope_user])
      end

      let_it_be(:assigned_mr_in_second) do
        create(:merge_request, source_project: second_project, target_project: second_project,
          source_branch: 'assigned-second', assignees: [scope_user])
      end

      let_it_be(:review_mr_in_first) do
        create(:merge_request, source_project: first_project, target_project: first_project,
          source_branch: 'review-first', reviewers: [scope_user])
      end

      let_it_be(:review_mr_in_second) do
        create(:merge_request, source_project: second_project, target_project: second_project,
          source_branch: 'review-second', reviewers: [scope_user])
      end

      let_it_be(:merged_review_mr) do
        create(:merge_request, :merged, source_project: first_project, target_project: first_project,
          source_branch: 'review-merged', reviewers: [scope_user])
      end

      let_it_be(:inaccessible_mr) do
        create(:merge_request, source_project: private_project, target_project: private_project,
          source_branch: 'private-mr', author: scope_user, assignees: [scope_user], reviewers: [scope_user])
      end

      let(:current_user) { scope_user }

      before_all do
        first_project.add_developer(scope_user)
        second_project.add_developer(scope_user)
      end

      context 'when scope is created_by_me' do
        let(:params) { { scope: 'created_by_me' } }

        it 'returns authored merge requests across readable projects with project fullPath', :aggregate_failures do
          result = tool.execute
          nodes = result[:structuredContent]['nodes']

          expect(result[:isError]).to be(false)
          expect(result_iids(result)).to contain_exactly(authored_mr_in_first.iid.to_s, authored_mr_in_second.iid.to_s)
          expect(nodes.map { |node| node.dig('project', 'fullPath') })
            .to contain_exactly(first_project.full_path, second_project.full_path)
        end
      end

      context 'when scope is assigned_to_me' do
        let(:params) { { scope: 'assigned_to_me' } }

        it 'returns assigned merge requests across readable projects with project fullPath', :aggregate_failures do
          result = tool.execute
          nodes = result[:structuredContent]['nodes']

          expect(result[:isError]).to be(false)
          expect(result_iids(result)).to contain_exactly(assigned_mr_in_first.iid.to_s, assigned_mr_in_second.iid.to_s)
          expect(nodes.map { |node| node.dig('project', 'fullPath') })
            .to contain_exactly(first_project.full_path, second_project.full_path)
        end
      end

      context 'when scope is review_requested' do
        let(:params) { { scope: 'review_requested' } }

        it 'returns review-requested merge requests across readable projects with project fullPath',
          :aggregate_failures do
          result = tool.execute
          nodes = result[:structuredContent]['nodes']

          expect(result[:isError]).to be(false)
          expect(result_iids(result)).to contain_exactly(
            review_mr_in_first.iid.to_s,
            review_mr_in_second.iid.to_s,
            merged_review_mr.iid.to_s
          )
          expect(nodes.map { |node| node.dig('project', 'fullPath') })
            .to contain_exactly(first_project.full_path, second_project.full_path, first_project.full_path)
        end

        context 'with state opened' do
          let(:params) { { scope: 'review_requested', state: 'opened' } }

          it 'excludes merged merge requests' do
            expect(result_iids(tool.execute))
              .to contain_exactly(review_mr_in_first.iid.to_s, review_mr_in_second.iid.to_s)
          end
        end
      end

      context 'when currentUser resolves to nil' do
        let(:params) { { scope: 'review_requested' } }

        before do
          allow(GitlabSchema).to receive(:execute).and_return({ 'data' => { 'currentUser' => nil } })
        end

        it 'returns the default not-found error', :aggregate_failures do
          result = tool.execute

          expect(result[:isError]).to be(true)
          expect(result[:reason]).to eq(:not_found)
          expect(result[:content].first[:text]).to eq('Operation returned no data')
        end
      end
    end
  end
end
