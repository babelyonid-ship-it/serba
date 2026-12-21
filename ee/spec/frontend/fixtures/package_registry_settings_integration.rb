# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Package and container registry settings Integration (GraphQL fixtures)', type: :request,
  feature_category: :container_registry do
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  let_it_be(:user) { create(:user, name: 'Registry Maintainer', username: 'registry-maintainer') }
  let_it_be(:namespace) { create(:group, name: 'registry-settings-fixtures', path: 'registry-settings-fixtures') }

  let_it_be(:project) do
    create(:project, namespace: namespace, name: 'settings-project', path: 'settings-project',
      maintainers: user).tap do |project|
      project.container_expiration_policy.update!(enabled: true)
    end
  end

  # Rules are created per example, so the base fixtures stay empty and every
  # fixture describes the same project the frontend asks for.
  let(:package_protection_rule) { create(:package_protection_rule, project: project) }

  let(:container_repository_protection_rule) do
    create(:container_registry_protection_rule,
      project: project,
      minimum_access_level_for_push: :maintainer,
      minimum_access_level_for_delete: :owner
    )
  end

  let(:container_protection_tag_rule) do
    create(:container_registry_protection_tag_rule,
      project: project,
      minimum_access_level_for_push: Gitlab::Access::MAINTAINER,
      minimum_access_level_for_delete: Gitlab::Access::OWNER
    )
  end

  base_output_path = 'graphql/packages_and_registries/settings/integration/'

  before do
    stub_container_registry_config(enabled: true)
    allow(ContainerRegistry::GitlabApiClient).to receive(:supports_gitlab_api?).and_return(true)
  end

  def post_fixture_query(query, variables)
    post_graphql(query, current_user: user, variables: variables)
  end

  def settings_query(file)
    get_graphql_query_as_string("packages_and_registries/settings/project/graphql/#{file}")
  end

  def gid(record)
    record.to_global_id.to_s
  end

  describe GraphQL::Query, 'package protection rules' do
    it "#{base_output_path}get_project_package_protection_rules.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_packages_protection_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :packages_protection_rules, :nodes)).to be_empty
    end

    it "#{base_output_path}get_project_package_protection_rules_with_rule.query.graphql.json" do
      package_protection_rule

      post_fixture_query(
        settings_query('queries/get_packages_protection_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :packages_protection_rules, :nodes).size).to eq(1)
    end

    it "#{base_output_path}create_packages_protection_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/create_packages_protection_rule.mutation.graphql'),
        {
          input: {
            projectPath: project.full_path,
            packageNamePattern: 'v.*',
            packageType: 'PYPI',
            minimumAccessLevelForPush: 'OWNER'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:create_packages_protection_rule, :errors)).to be_empty
    end

    it "#{base_output_path}update_packages_protection_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/update_packages_protection_rule.mutation.graphql'),
        {
          input: {
            id: gid(package_protection_rule),
            packageNamePattern: 'v1.*',
            packageType: 'PYPI',
            minimumAccessLevelForPush: 'ADMIN'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:update_packages_protection_rule, :errors)).to be_empty
    end

    it "#{base_output_path}delete_packages_protection_rule.mutation.graphql.json" do
      rule = create(:package_protection_rule, project: project)

      post_fixture_query(
        settings_query('mutations/delete_packages_protection_rule.mutation.graphql'),
        { input: { id: gid(rule) } }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:delete_packages_protection_rule, :errors)).to be_empty
    end
  end

  describe GraphQL::Query, 'packages cleanup policy' do
    it "#{base_output_path}get_project_packages_cleanup_policy.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_packages_cleanup_policy.query.graphql'),
        { projectPath: project.full_path }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :packages_cleanup_policy)).to be_present
    end
  end

  describe GraphQL::Query, 'container protection repository rules' do
    it "#{base_output_path}get_project_container_protection_repository_rules.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_container_protection_repository_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_protection_repository_rules, :nodes)).to be_empty
    end

    it "#{base_output_path}get_project_container_protection_repository_rules_with_rule.query.graphql.json" do
      container_repository_protection_rule

      post_fixture_query(
        settings_query('queries/get_container_protection_repository_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_protection_repository_rules, :nodes).size).to eq(1)
    end

    it "#{base_output_path}create_container_protection_repository_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/create_container_protection_repository_rule.mutation.graphql'),
        {
          input: {
            projectPath: project.full_path,
            repositoryPathPattern: "#{project.full_path}/*test*",
            minimumAccessLevelForPush: 'OWNER',
            minimumAccessLevelForDelete: 'MAINTAINER'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:create_container_protection_repository_rule, :errors)).to be_empty
    end

    it "#{base_output_path}update_container_protection_repository_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/update_container_protection_repository_rule.mutation.graphql'),
        {
          input: {
            id: gid(container_repository_protection_rule),
            repositoryPathPattern: "#{project.full_path}/*test*-updated",
            minimumAccessLevelForPush: 'ADMIN'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:update_container_protection_repository_rule, :errors)).to be_empty
    end

    it "#{base_output_path}delete_container_protection_repository_rule.mutation.graphql.json" do
      rule = create(:container_registry_protection_rule, project: project)

      post_fixture_query(
        settings_query('mutations/delete_container_protection_repository_rule.mutation.graphql'),
        { input: { id: gid(rule) } }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:delete_container_protection_repository_rule, :errors)).to be_empty
    end
  end

  describe GraphQL::Query, 'container protection tag rules' do
    it "#{base_output_path}get_project_container_protection_tag_rules.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_container_protection_tag_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_protection_tag_rules, :nodes)).to be_empty
    end

    it "#{base_output_path}get_project_container_protection_tag_rules_with_rule.query.graphql.json" do
      container_protection_tag_rule

      post_fixture_query(
        settings_query('queries/get_container_protection_tag_rules.query.graphql'),
        { projectPath: project.full_path, first: 10 }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_protection_tag_rules, :nodes).size).to eq(1)
    end

    it "#{base_output_path}create_container_protection_tag_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/create_container_protection_tag_rule.mutation.graphql'),
        {
          input: {
            projectPath: project.full_path,
            tagNamePattern: 'v.*',
            minimumAccessLevelForPush: 'OWNER',
            minimumAccessLevelForDelete: 'ADMIN'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:create_container_protection_tag_rule, :errors)).to be_empty
    end

    it "#{base_output_path}update_container_protection_tag_rule.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/update_container_protection_tag_rule.mutation.graphql'),
        {
          input: {
            id: gid(container_protection_tag_rule),
            tagNamePattern: 'v1.*',
            minimumAccessLevelForPush: 'MAINTAINER',
            minimumAccessLevelForDelete: 'MAINTAINER'
          }
        }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:update_container_protection_tag_rule, :errors)).to be_empty
    end

    it "#{base_output_path}delete_container_protection_tag_rule.mutation.graphql.json" do
      rule = create(:container_registry_protection_tag_rule, project: project)

      post_fixture_query(
        settings_query('mutations/delete_container_protection_tag_rule.mutation.graphql'),
        { input: { id: gid(rule) } }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:delete_container_protection_tag_rule, :errors)).to be_empty
    end
  end

  describe GraphQL::Query, 'container expiration policy' do
    it "#{base_output_path}get_project_expiration_policy_enabled.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_expiration_policy_enabled.query.graphql'),
        { projectPath: project.full_path }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_tags_expiration_policy, :enabled)).to be(true)
    end

    it "#{base_output_path}get_project_expiration_policy_enabled_empty.query.graphql.json" do
      ContainerExpirationPolicy.where(project: project).delete_all

      post_fixture_query(
        settings_query('queries/get_expiration_policy_enabled.query.graphql'),
        { projectPath: project.full_path }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_tags_expiration_policy)).to be_nil
    end
  end

  describe GraphQL::Query, 'container expiration policy cleanup form' do
    let(:update_policy_input) do
      {
        projectPath: project.full_path,
        enabled: true,
        cadence: 'EVERY_DAY',
        keepN: 'FIFTY_TAGS',
        nameRegexKeep: 'stable',
        olderThan: 'SEVEN_DAYS',
        nameRegex: '.*-production'
      }
    end

    it "#{base_output_path}get_project_expiration_policy.query.graphql.json" do
      post_fixture_query(
        settings_query('queries/get_expiration_policy.query.graphql'),
        { projectPath: project.full_path }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_tags_expiration_policy, :enabled)).to be(true)
    end

    it "#{base_output_path}get_project_expiration_policy_empty.query.graphql.json" do
      ContainerExpirationPolicy.where(project: project).delete_all

      post_fixture_query(
        settings_query('queries/get_expiration_policy.query.graphql'),
        { projectPath: project.full_path }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :container_tags_expiration_policy)).to be_nil
    end

    it "#{base_output_path}update_container_tags_expiration_policy.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/update_container_expiration_policy.mutation.graphql'),
        { input: update_policy_input }
      )

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:update_container_expiration_policy, :errors)).to be_empty
    end

    it "#{base_output_path}update_container_tags_expiration_policy_invalid_regex.mutation.graphql.json" do
      post_fixture_query(
        settings_query('mutations/update_container_expiration_policy.mutation.graphql'),
        { input: update_policy_input.merge(nameRegex: '*-production') }
      )

      expect(graphql_errors.first['message']).to include('is an invalid regexp')
    end
  end
end
