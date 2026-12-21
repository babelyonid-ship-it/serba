# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User with read_container_registry_protection_rule custom role',
  feature_category: :container_registry do
  include ApiHelpers
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, :private, :in_group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:role) do
    create(:member_role, :guest, namespace: project.group, read_container_registry_protection_rule: true)
  end

  let_it_be(:repository_rule) { create(:container_registry_protection_rule, project: project) }
  let_it_be(:tag_rule) { create(:container_registry_protection_tag_rule, project: project) }
  let_it_be(:repository_rules_url) { "/projects/#{project.id}/registry/protection/repository/rules" }
  let_it_be(:tag_rules_url) { "/projects/#{project.id}/registry/protection/tag/rules" }

  before do
    stub_licensed_features(custom_roles: true)
  end

  context 'when the user has the custom role' do
    before_all do
      create(:project_member, :guest, member_role: role, user: user, project: project)
    end

    it 'lists the repository protection rules', :aggregate_failures do
      get api(repository_rules_url, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to contain_exactly(repository_rule.id)
    end

    it 'lists the tag protection rules', :aggregate_failures do
      get api(tag_rules_url, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to contain_exactly(tag_rule.id)
    end

    it 'does not create a repository protection rule' do
      post api(repository_rules_url, user),
        params: { repository_path_pattern: "#{project.full_path}/other", minimum_access_level_for_push: 'maintainer' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not update a repository protection rule' do
      patch api("#{repository_rules_url}/#{repository_rule.id}", user),
        params: { minimum_access_level_for_push: 'owner' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not create a tag protection rule' do
      post api(tag_rules_url, user),
        params: { tag_name_pattern: 'release-*', minimum_access_level_for_push: 'maintainer',
                  minimum_access_level_for_delete: 'maintainer' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not update a tag protection rule' do
      patch api("#{tag_rules_url}/#{tag_rule.id}", user), params: { tag_name_pattern: 'changed-*' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not delete a repository protection rule' do
      delete api("#{repository_rules_url}/#{repository_rule.id}", user)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not delete a tag protection rule' do
      delete api("#{tag_rules_url}/#{tag_rule.id}", user)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'reads the rules with GraphQL', :aggregate_failures do
      query = graphql_query_for(:project, { full_path: project.full_path },
        "#{query_graphql_field(:containerProtectionRepositoryRules, {}, 'nodes { id }')} " \
          "#{query_graphql_field(:containerProtectionTagRules, {}, 'nodes { id }')}")

      post_graphql(query, current_user: user)

      expect(graphql_data_at(:project, :containerProtectionRepositoryRules, :nodes, :id))
        .to contain_exactly(repository_rule.to_gid.to_s)
      expect(graphql_data_at(:project, :containerProtectionTagRules, :nodes, :id))
        .to contain_exactly(tag_rule.to_gid.to_s)
    end

    context 'with immutable tag rules licensed' do
      let_it_be(:immutable_tag_rule) do
        create(:container_registry_protection_tag_rule, :immutable, project: project, tag_name_pattern: 'immutable-*')
      end

      before do
        stub_licensed_features(custom_roles: true, container_registry_immutable_tag_rules: true)
      end

      it 'reads the immutable tag rules with GraphQL' do
        query = graphql_query_for(:project, { full_path: project.full_path },
          query_graphql_field(:containerProtectionTagRules, {}, 'nodes { id }'))

        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project, :containerProtectionTagRules, :nodes, :id))
          .to contain_exactly(tag_rule.to_gid.to_s, immutable_tag_rule.to_gid.to_s)
      end
    end

    context 'when the container registry is only visible to project members' do
      before do
        project.project_feature.update!(container_registry_access_level: ProjectFeature::PRIVATE)
      end

      it 'lists the repository and tag protection rules', :aggregate_failures do
        get api(repository_rules_url, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response.pluck('id')).to contain_exactly(repository_rule.id)

        get api(tag_rules_url, user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response.pluck('id')).to contain_exactly(tag_rule.id)
      end

      it 'does not list the container repositories' do
        get api("/projects/#{project.id}/registry/repositories", user)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end
  end

  describe 'GraphQL mutations' do
    before_all do
      create(:project_member, :guest, member_role: role, user: user, project: project)
    end

    it 'does not create a tag protection rule' do
      mutation = graphql_mutation(:create_container_protection_tag_rule,
        { project_path: project.full_path, tag_name_pattern: 'release-*',
          minimum_access_level_for_push: 'MAINTAINER', minimum_access_level_for_delete: 'MAINTAINER' })

      expect { post_graphql_mutation(mutation, current_user: user) }
        .not_to change { ::ContainerRegistry::Protection::TagRule.count }
      expect_graphql_errors_to_include(/you don't have permission/)
    end

    it 'does not update a tag protection rule' do
      mutation = graphql_mutation(:update_container_protection_tag_rule,
        { id: tag_rule.to_global_id, tag_name_pattern: 'changed-*' })

      post_graphql_mutation(mutation, current_user: user)

      expect_graphql_errors_to_include(/you don't have permission/)
      expect(tag_rule.reload.tag_name_pattern).not_to eq('changed-*')
    end

    it 'does not create a repository protection rule' do
      mutation = graphql_mutation(:create_container_protection_repository_rule,
        { project_path: project.full_path, repository_path_pattern: "#{project.full_path}/other",
          minimum_access_level_for_push: 'MAINTAINER' })

      expect { post_graphql_mutation(mutation, current_user: user) }
        .not_to change { ::ContainerRegistry::Protection::Rule.count }
      expect_graphql_errors_to_include(/you don't have permission/)
    end
  end

  context 'when the user is a guest without the custom permission' do
    let_it_be(:guest) { create(:user, guest_of: project) }

    it 'denies listing the tag protection rules' do
      get api(tag_rules_url, guest)

      expect(response).to have_gitlab_http_status(:forbidden)
    end
  end
end
