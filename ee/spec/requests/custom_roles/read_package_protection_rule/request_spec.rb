# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User with read_package_protection_rule custom role', feature_category: :package_registry do
  include ApiHelpers
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :private, :in_group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:role) { create(:member_role, :guest, namespace: project.group, read_package_protection_rule: true) }
  let_it_be(:rule) { create(:package_protection_rule, project: project) }
  let_it_be(:url) { "/projects/#{project.id}/packages/protection/rules" }

  before do
    stub_licensed_features(custom_roles: true)
  end

  context 'when the user has the custom role' do
    before_all do
      create(:project_member, :guest, member_role: role, user: user, project: project)
    end

    it 'lists the package protection rules', :aggregate_failures do
      get api(url, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to contain_exactly(rule.id)
    end

    it 'does not create a package protection rule' do
      post api(url, user), params: { package_name_pattern: '@my_scope/other', package_type: 'npm',
                                     minimum_access_level_for_push: 'maintainer' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not update a package protection rule' do
      patch api("#{url}/#{rule.id}", user), params: { package_name_pattern: '@my_scope/changed' }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'does not delete a package protection rule' do
      delete api("#{url}/#{rule.id}", user)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    describe 'GraphQL mutations' do
      it 'does not create a package protection rule' do
        mutation = graphql_mutation(:create_packages_protection_rule,
          { project_path: project.full_path, package_name_pattern: '@my_scope/other', package_type: 'NPM',
            minimum_access_level_for_push: 'MAINTAINER' })

        expect { post_graphql_mutation(mutation, current_user: user) }
          .not_to change { ::Packages::Protection::Rule.count }
        expect_graphql_errors_to_include(/you don't have permission/)
      end

      it 'does not update a package protection rule' do
        mutation = graphql_mutation(:update_packages_protection_rule,
          { id: rule.to_global_id, package_name_pattern: '@my_scope/changed' })

        post_graphql_mutation(mutation, current_user: user)

        expect_graphql_errors_to_include(/you don't have permission/)
        expect(rule.reload.package_name_pattern).not_to eq('@my_scope/changed')
      end

      it 'does not delete a package protection rule' do
        mutation = graphql_mutation(:delete_packages_protection_rule, { id: rule.to_global_id })

        expect { post_graphql_mutation(mutation, current_user: user) }
          .not_to change { ::Packages::Protection::Rule.count }
        expect_graphql_errors_to_include(/you don't have permission/)
      end
    end

    it 'reads the rules with GraphQL' do
      query = graphql_query_for(:project, { full_path: project.full_path },
        query_nodes(:packagesProtectionRules, 'id'))

      post_graphql(query, current_user: user)

      expect(graphql_data_at(:project, :packagesProtectionRules, :nodes, :id)).to contain_exactly(rule.to_gid.to_s)
    end
  end

  context 'when the user is a guest without the custom permission' do
    let_it_be(:guest) { create(:user, guest_of: project) }

    it 'denies listing the package protection rules' do
      get api(url, guest)

      expect(response).to have_gitlab_http_status(:forbidden)
    end
  end
end
