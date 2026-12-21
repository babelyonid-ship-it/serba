# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying classic chat access in a project', :saas, feature_category: :duo_chat do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be_with_reload(:group) { create(:group_with_plan, plan: :premium_plan) }
  let_it_be_with_reload(:project) { create(:project, :public, group: group) }

  let(:query) do
    <<~GRAPHQL
      query {
        project(fullPath: "#{project.full_path}") {
          duoClassicChatAvailable
        }
        currentUser {
          duoClassicChatAvailable
        }
      }
    GRAPHQL
  end

  let(:project_response) { graphql_data.dig('project', 'duoClassicChatAvailable') }

  include_context 'with duo features enabled and ai chat available for group on SaaS'

  before_all do
    group.add_guest(current_user)
  end

  context 'when the user can use classic chat in the project' do
    it 'returns true, as the chat panel does for the project', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(project_response).to be(true)
      expect(project_response)
        .to eq(::Gitlab::Llm::DuoChat.new(user: current_user, container: project).classic_chat_available?)
    end
  end

  context 'when GitLab Duo is turned off for the project' do
    let(:user_response) { graphql_data.dig('currentUser', 'duoClassicChatAvailable') }

    before do
      project.project_setting.update!(duo_features_enabled: false)
    end

    it 'returns false for the project while the user-level field stays true', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(project_response).to be(false)
      expect(user_response).to be(true)
    end
  end

  context 'when the user cannot use classic chat' do
    it 'returns false' do
      post_graphql(query, current_user: create(:user))

      expect(project_response).to be(false)
    end
  end

  context 'when the project is private and the user is not a member' do
    before do
      project.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
    end

    it 'does not return the project' do
      post_graphql(query, current_user: create(:user))

      expect(graphql_data['project']).to be_nil
    end
  end

  context 'when requested for a list of projects' do
    let(:list_query) do
      <<~GRAPHQL
        query {
          group(fullPath: "#{group.full_path}") {
            projects(includeSubgroups: true) {
              nodes {
                fullPath
                duoClassicChatAvailable
              }
            }
          }
        }
      GRAPHQL
    end

    let(:list_response) do
      graphql_data.dig('group', 'projects', 'nodes').to_h { |node| [node['fullPath'], node['duoClassicChatAvailable']] }
    end

    it 'answers for each project' do
      duo_off_project = create(:project, :public, group: group)
      duo_off_project.project_setting.update!(duo_features_enabled: false)

      post_graphql(list_query, current_user: current_user)

      expect(list_response).to eq(project.full_path => true, duo_off_project.full_path => false)
    end

    it 'does not run more queries for more projects', :request_store, :aggregate_failures do
      subgroup = create(:group, parent: group)
      create(:project, :public, group: subgroup)

      post_graphql(list_query, current_user: current_user) # warm up

      control = ActiveRecord::QueryRecorder.new { post_graphql(list_query, current_user: current_user) }

      create_list(:project, 2, :public, group: group)
      create_list(:project, 2, :public, group: subgroup)

      expect { post_graphql(list_query, current_user: current_user) }.not_to exceed_query_limit(control)
      expect(list_response.values).to eq([true] * 6)
    end
  end

  context 'when user is not logged in' do
    it 'returns false', :aggregate_failures do
      post_graphql(query, current_user: nil)

      expect(project_response).to be(false)
      expect(graphql_data['currentUser']).to be_nil
    end
  end
end
