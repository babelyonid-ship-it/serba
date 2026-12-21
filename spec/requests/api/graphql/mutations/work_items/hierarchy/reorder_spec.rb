# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Reorder a work item in the hierarchy tree', feature_category: :team_planning do
  include GraphqlHelpers

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:guest) { create(:user, guest_of: group) }

  let_it_be(:parent_work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:child1) { create(:work_item, :task, project: project) }
  let_it_be(:child2) { create(:work_item, :task, project: project) }
  let_it_be(:child3) { create(:work_item, :task, project: project) }

  let_it_be(:child1_link) do
    create(:parent_link, work_item_parent: parent_work_item, work_item: child1, relative_position: 20)
  end

  let_it_be(:child2_link) do
    create(:parent_link, work_item_parent: parent_work_item, work_item: child2, relative_position: 30)
  end

  let_it_be(:child3_link) do
    create(:parent_link, work_item_parent: parent_work_item, work_item: child3, relative_position: 40)
  end

  let(:mutation) do
    graphql_mutation(:workItemsHierarchyReorder, input.merge('id' => work_item.to_global_id.to_s), fields)
  end

  let(:mutation_response) { graphql_mutation_response(:work_items_hierarchy_reorder) }

  describe 'reordering' do
    let(:work_item) { child3 }

    let(:fields) do
      <<~FIELDS
        workItem {
          id
        }
        adjacentWorkItem {
          id
        }
        parentWorkItem {
          id
        }
        errors
      FIELDS
    end

    context 'when user lacks permissions' do
      let(:current_user) { create(:user) }

      let(:input) do
        { 'adjacentWorkItemId' => child1.to_gid.to_s, 'relativePosition' => 'AFTER' }
      end

      it 'returns an error' do
        post_graphql_mutation(mutation, current_user: current_user)

        expect_graphql_errors_to_include(
          "The resource that you are attempting to access does not " \
            "exist or you don't have permission to perform this action"
        )
      end
    end

    context 'when user can read the work item but is not a member of its public project' do
      let_it_be(:public_project) { create(:project, :public) }
      let_it_be(:work_item) { create(:work_item, :task, project: public_project) }
      let_it_be(:adjacent_item) { create(:work_item, :task, project: public_project) }
      let_it_be(:current_user) { create(:user) }

      let(:input) do
        { 'adjacentWorkItemId' => adjacent_item.to_gid.to_s, 'relativePosition' => 'BEFORE' }
      end

      it 'returns an error' do
        post_graphql_mutation(mutation, current_user: current_user)

        expect_graphql_errors_to_include(
          "The resource that you are attempting to access does not " \
            "exist or you don't have permission to perform this action"
        )
      end
    end

    context 'when user has permissions' do
      let(:current_user) { guest }
      let(:adjacent_item) { child1 }

      let(:input) do
        { 'adjacentWorkItemId' => adjacent_item.to_gid.to_s, 'relativePosition' => position }
      end

      shared_examples 'reorders item position' do |relative_position|
        let(:position) { relative_position }

        it 'moves the item to the specified position in relation to the adjacent item' do
          post_graphql_mutation(mutation, current_user: current_user)

          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['errors']).to be_empty
          expect(parent_work_item.reload.work_item_children_by_relative_position).to eq(reorders_items)

          expect(mutation_response['workItem']['id']).to eq(work_item.to_gid.to_s)
          expect(mutation_response['parentWorkItem']['id']).to eq(parent_work_item.to_gid.to_s)
          expect(mutation_response['adjacentWorkItem']['id']).to eq(adjacent_item.to_gid.to_s)
        end
      end

      it_behaves_like 'reorders item position', 'AFTER' do
        let(:reorders_items) { [child1, work_item, child2] }
      end

      it_behaves_like 'reorders item position', 'BEFORE' do
        let(:reorders_items) { [work_item, child1, child2] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', :update_work_item_hierarchy do
        let(:user) { current_user }
        let(:boundary_object) { project }
        let(:input) do
          { 'adjacentWorkItemId' => child1.to_gid.to_s, 'relativePosition' => 'AFTER' }
        end

        let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
      end

      context 'when the adjacent item is in a public project the user is not a member of' do
        let_it_be(:non_member_public_project) { create(:project, :public) }
        let_it_be(:adjacent_item) { create(:work_item, :task, project: non_member_public_project) }
        let_it_be(:adjacent_item_link) do
          create(:parent_link, work_item_parent: parent_work_item, work_item: adjacent_item, relative_position: 10)
        end

        it_behaves_like 'reorders item position', 'AFTER' do
          let(:reorders_items) { [adjacent_item, work_item, child1, child2] }
        end
      end

      context 'when the adjacent item is in a private project the user is not a member of' do
        let_it_be(:non_member_private_project) { create(:project, :private) }
        let_it_be(:adjacent_item) { create(:work_item, :task, project: non_member_private_project) }
        let_it_be(:adjacent_item_link) do
          create(:parent_link, work_item_parent: parent_work_item, work_item: adjacent_item, relative_position: 10)
        end

        let(:input) { { 'adjacentWorkItemId' => adjacent_item.to_gid.to_s, 'relativePosition' => 'AFTER' } }

        it 'returns an error and does not reorder the item' do
          expect { post_graphql_mutation(mutation, current_user: current_user) }
            .not_to change { child3_link.reload.relative_position }

          expect_graphql_errors_to_include(
            "The resource that you are attempting to access does not " \
              "exist or you don't have permission to perform this action"
          )
        end
      end
    end

    context 'with the work item hierarchy reorder rate limit' do
      let(:current_user) { guest }
      let(:input) { { 'adjacentWorkItemId' => child1.to_gid.to_s, 'relativePosition' => 'AFTER' } }

      it_behaves_like 'rate limited endpoint', rate_limit_key: :work_item_hierarchy_reorder, graphql: true do
        let_it_be(:other_guest) { create(:user, guest_of: group) }

        def request
          post_graphql_mutation(mutation, current_user: current_user)
        end

        def request_with_second_scope
          post_graphql_mutation(mutation, current_user: other_guest)
        end
      end

      context 'when the work_item_hierarchy_reorder_rate_limit feature flag is disabled' do
        before do
          stub_feature_flags(work_item_hierarchy_reorder_rate_limit: false)
        end

        it 'does not check the rate limit' do
          allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
          expect(::Gitlab::ApplicationRateLimiter).not_to receive(:throttled?)
            .with(:work_item_hierarchy_reorder, any_args)

          post_graphql_mutation(mutation, current_user: current_user)

          expect(mutation_response['errors']).to be_empty
        end
      end
    end
  end
end
