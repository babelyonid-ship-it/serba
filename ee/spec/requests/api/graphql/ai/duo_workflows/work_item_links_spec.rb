# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Duo Agent Platform session <-> work item links', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:public_project) { create(:project, :public) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

  # The work item we start the traversal from, and a second one the session created.
  let_it_be(:source_artifact) { create(:work_item, project: project) }
  let_it_be(:other_artifact) { create(:work_item, project: project) }

  def create_artifact(project)
    create(:work_item, project: project)
  end

  it_behaves_like 'a GraphQL API for Duo Agent Platform session links', artifact: :work_item

  context 'when querying the authors of the work items a session links' do
    let(:query) do
      graphql_query_for(:duo_workflow_workflows, { workflow_id: workflow.to_global_id.to_s }, <<~GRAPHQL)
        nodes {
          workItemLinks {
            nodes {
              workItem {
                id
                author { id name }
              }
            }
          }
        }
      GRAPHQL
    end

    def create_authored_link
      work_item = create(:work_item, project: project, author: create(:user))
      create(:duo_workflows_workflow_work_item, workflow: workflow, work_item: work_item, link_type: :created)
    end

    before_all do
      create_authored_link
    end

    before do
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
      allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
        allow(authorizer).to receive(:allowed_to_use?).and_return(true)
      end
    end

    it 'does not N+1 on the authors' do
      post_graphql(query, current_user: user)
      control = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: user) }
      expect(graphql_errors).to be_nil

      2.times { create_authored_link }

      expect { post_graphql(query, current_user: user) }.not_to exceed_query_limit(control)
      author_ids = graphql_data_at(:duo_workflow_workflows, :nodes, 0, :work_item_links, :nodes, :work_item,
        :author, :id)
      expect(author_ids.compact.uniq.size).to eq(3)
    end
  end
end
