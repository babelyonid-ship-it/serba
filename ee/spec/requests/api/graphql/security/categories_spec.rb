# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group Security Categories', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  before do
    stub_licensed_features(security_attributes: true)
  end

  describe 'Query security categories' do
    let(:query) do
      <<~QUERY
        query($fullPath: ID!) {
          group(fullPath: $fullPath) {
            id
            securityCategories {
              name
              description
              editableState
              id
              multipleSelection
              templateType
              securityAttributes {
                name
                color
                description
                editableState
                id
              }
            }
          }
        }
      QUERY
    end

    let(:variables) { { fullPath: group.full_path } }

    subject(:execute_query) do
      post_graphql(query, current_user: current_user, variables: variables)
    end

    context 'when user does not have permission' do
      it 'returns null security categories without errors', :aggregate_failures do
        execute_query

        expect_graphql_errors_to_be_empty
        expect(graphql_data['group']).not_to be_nil
        expect(graphql_data['group']['securityCategories']).to be_nil
      end
    end

    context 'when user has permission' do
      before_all do
        group.add_owner(current_user)
      end

      context 'when no custom categories exist' do
        it 'returns default categories with namespace_id populated' do
          execute_query
          expect(graphql_errors).to be_nil

          categories = graphql_data_at(:group, :securityCategories)
          expect(categories).not_to be_empty

          expect(categories).to include(
            hash_including(
              'name' => be_present,
              'description' => be_present,
              'editableState' => be_present,
              'id' => be_present,
              'multipleSelection' => be_in([true, false]),
              'templateType' => be_present
            )
          )

          categories.each do |category|
            expect(category['securityAttributes']).to be_an(Array)
            next unless category['securityAttributes'].any?

            expect(category['securityAttributes'].first).to include(
              'name' => be_present,
              'color' => be_present,
              'description' => be_present,
              'editableState' => be_present,
              'id' => be_present
            )
          end
        end
      end

      context 'when custom categories exist' do
        let_it_be(:custom_category) do
          create(:security_category,
            namespace: group,
            name: 'Custom Security Category',
            description: 'A custom category for testing',
            multiple_selection: true)
        end

        let_it_be(:security_attribute) do
          create(:security_attribute,
            security_category: custom_category,
            namespace: group,
            name: 'Critical',
            color: '#FF0000',
            description: 'Critical security attribute')
        end

        it 'returns custom categories' do
          execute_query
          expect(graphql_errors).to be_nil

          categories = graphql_data_at(:group, :securityCategories)
          custom = categories.first
          expect(custom).to include(
            'name' => 'Custom Security Category',
            'description' => 'A custom category for testing',
            'multipleSelection' => true,
            'id' => custom_category.to_gid.to_s
          )

          expect(custom['securityAttributes']).to include(
            hash_including(
              'name' => 'Critical',
              'color' => '#FF0000',
              'description' => 'Critical security attribute',
              'id' => security_attribute.to_gid.to_s
            )
          )
        end
      end

      context 'when authenticated with a granular personal access token' do
        let(:user) { current_user }
        let(:boundary_object) { group }
        let(:request) { post_graphql(query, variables: variables, token: { personal_access_token: pat }) }

        it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_group read_security_attribute]

        context 'with read_group alone' do
          let(:pat) do
            create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(group),
              permissions: [::Authz::PermissionGroups::Assignable.preferred_for_permission(:read_group).name])
          end

          it 'returns the group without its categories', :aggregate_failures do
            request

            expect(graphql_data['group']).to eq('id' => group.to_global_id.to_s, 'securityCategories' => nil)
            expect(graphql_errors.pluck('path')).to contain_exactly(['group', 'securityCategories', 0])
          end
        end

        context 'with read_group and read_security_attribute' do
          let(:pat) do
            create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(group),
              permissions: %i[read_group read_security_attribute].map do |permission|
                ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
              end)
          end

          it 'returns the default categories and their attributes', :aggregate_failures do
            request

            expect_graphql_errors_to_be_empty
            expect(graphql_data_at(:group, :security_categories, :template_type)).to all(be_present)
            expect(graphql_data_at(:group, :security_categories, :security_attributes, :id)).to all(be_present)
          end

          context 'with a custom category' do
            let_it_be(:custom_category) { create(:security_category, namespace: group, name: 'Custom') }
            let_it_be(:security_attribute) do
              create(:security_attribute, security_category: custom_category, namespace: group, name: 'Critical')
            end

            it 'returns the category and its attributes', :aggregate_failures do
              request

              expect_graphql_errors_to_be_empty
              expect(graphql_data_at(:group, :security_categories, :id)).to contain_exactly(custom_category.to_gid.to_s)
              expect(graphql_data_at(:group, :security_categories, :security_attributes, :id))
                .to contain_exactly(security_attribute.to_gid.to_s)
            end

            it 'avoids N+1 queries' do
              control = ActiveRecord::QueryRecorder.new { request }

              other_category = create(:security_category, namespace: group, name: 'Other')
              create(:security_attribute, security_category: other_category, namespace: group, name: 'High')

              expect do
                post_graphql(query, variables: variables, token: { personal_access_token: pat })
              end.not_to exceed_query_limit(control)
            end
          end
        end
      end
    end
  end

  describe 'Query project security categories' do
    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:subgroup) { create(:group, :private, parent: private_group) }
    let_it_be(:private_project) { create(:project, :private, group: subgroup) }
    let_it_be(:custom_category) { create(:security_category, namespace: private_group, name: 'Business Impact') }
    let_it_be(:security_attribute) do
      create(:security_attribute, security_category: custom_category, namespace: private_group, name: 'Critical')
    end

    let(:query) do
      graphql_query_for(:project, { full_path: private_project.full_path },
        query_graphql_field(:security_categories, {}, 'id securityAttributes { id }'))
    end

    subject(:execute_query) { post_graphql(query, current_user: current_user) }

    context 'when user is a project Maintainer without root group membership' do
      before_all do
        private_project.add_maintainer(current_user)
      end

      it 'returns the root group categories', :aggregate_failures do
        execute_query

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :security_categories, :id)).to contain_exactly(custom_category.to_gid.to_s)
        expect(graphql_data_at(:project, :security_categories, :security_attributes, :id))
          .to contain_exactly(security_attribute.to_gid.to_s)
      end
    end

    context 'when user is a project Guest' do
      before_all do
        private_project.add_guest(current_user)
      end

      it 'returns the project without its security categories', :aggregate_failures do
        execute_query

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project)).to be_present
        expect(graphql_data_at(:project, :security_categories)).to be_nil
      end
    end

    context 'when the root group has no categories of its own' do
      let_it_be(:empty_group) { create(:group, :private) }
      let_it_be(:empty_group_project) { create(:project, :private, group: empty_group) }

      let(:query) do
        graphql_query_for(:project, { full_path: empty_group_project.full_path },
          query_graphql_field(:security_categories, {}, 'templateType securityAttributes { id }'))
      end

      before_all do
        empty_group_project.add_maintainer(current_user)
      end

      it 'returns the default categories', :aggregate_failures do
        execute_query

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :security_categories).size)
          .to eq(Security::DefaultCategoriesHelper.default_categories.size)
        expect(graphql_data_at(:project, :security_categories, :template_type)).to all(be_present)
        expect(graphql_data_at(:project, :security_categories, :security_attributes, :id)).to all(be_present)
      end
    end

    context 'when the project is in a personal namespace' do
      let_it_be(:owner) { create(:user, :with_namespace) }
      let_it_be(:personal_project) { create(:project, :private, namespace: owner.namespace) }

      let(:query) do
        graphql_query_for(:project, { full_path: personal_project.full_path },
          query_graphql_field(:security_categories, {}, 'id'))
      end

      it 'returns no security categories', :aggregate_failures do
        post_graphql(query, current_user: owner)

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :security_categories)).to be_empty
      end
    end

    context 'when authenticated with a granular personal access token' do
      let(:assignable) { ::Authz::PermissionGroups::Assignable }
      let(:read_project) { assignable.preferred_for_permission(:read_project).name }
      let(:read_security_attribute) { assignable.preferred_for_permission(:read_security_attribute).name }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

      before_all do
        private_project.add_maintainer(current_user)
      end

      context 'with read_project on the project only' do
        let(:pat) do
          create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(private_project),
            permissions: [read_project])
        end

        it 'returns the project without its categories', :aggregate_failures do
          request

          expect(graphql_data_at(:project)).to be_present
          expect(graphql_data_at(:project, :security_categories)).to be_nil
          expect(graphql_errors.pluck('path')).to contain_exactly(['project', 'securityCategories', 0])
        end
      end

      context 'with read_project on the project and read_security_attribute on the root group' do
        let(:pat) do
          create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(private_project),
            permissions: [read_project],
            additional_scopes: [{
              boundary: ::Authz::Boundary.for(private_group), permissions: [read_security_attribute]
            }])
        end

        it 'returns the root group categories', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :security_categories, :id)).to contain_exactly(custom_category.to_gid.to_s)
        end
      end
    end

    context 'when querying many projects' do
      let_it_be(:other_project) { create(:project, :private, group: subgroup) }
      let_it_be(:group_without_categories) { create(:group, :private) }
      let_it_be(:project_with_defaults) { create(:project, :private, group: group_without_categories) }
      let_it_be(:other_root) { create(:group, :private) }
      let_it_be(:other_root_project) { create(:project, :private, group: other_root) }
      let_it_be(:other_root_category) { create(:security_category, namespace: other_root, name: 'Other') }
      let_it_be(:other_root_attribute) do
        create(:security_attribute, security_category: other_root_category, namespace: other_root, name: 'High')
      end

      before_all do
        [subgroup, group_without_categories, other_root].each { |g| g.add_maintainer(current_user) }
      end

      def projects_query(projects)
        graphql_query_for(:projects, { full_paths: projects.map(&:full_path) },
          query_graphql_field(:nodes, {}, 'fullPath securityCategories { id templateType securityAttributes { id } }'))
      end

      it 'returns the categories of each project top-level group', :aggregate_failures do
        post_graphql(projects_query([private_project, other_project, project_with_defaults, other_root_project]),
          current_user: current_user)

        expect_graphql_errors_to_be_empty
        categories = graphql_data_at(:projects, :nodes).to_h { |node| [node['fullPath'], node['securityCategories']] }

        expect(categories[private_project.full_path].pluck('id')).to contain_exactly(custom_category.to_gid.to_s)
        expect(categories[other_project.full_path].pluck('id')).to contain_exactly(custom_category.to_gid.to_s)
        expect(categories[other_root_project.full_path].pluck('id')).to contain_exactly(other_root_category.to_gid.to_s)
        expect(categories[project_with_defaults.full_path].size)
          .to eq(Security::DefaultCategoriesHelper.default_categories.size)
        expect(categories[project_with_defaults.full_path].pluck('templateType')).to all(be_present)
      end

      context 'when the user cannot read categories for some projects' do
        let_it_be(:guest_group) { create(:group, :private) }
        let_it_be(:guest_project) { create(:project, :private, group: guest_group) }

        before_all do
          guest_project.add_guest(current_user)
        end

        it 'returns null for those projects without errors', :aggregate_failures do
          post_graphql(projects_query([private_project, guest_project]), current_user: current_user)

          expect_graphql_errors_to_be_empty
          categories = graphql_data_at(:projects, :nodes).to_h { |node| [node['fullPath'], node['securityCategories']] }

          expect(categories[private_project.full_path].pluck('id')).to contain_exactly(custom_category.to_gid.to_s)
          expect(categories[guest_project.full_path]).to be_nil
        end
      end

      it 'loads categories and attributes once for all top-level groups', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new do
          post_graphql(projects_query([private_project, project_with_defaults, other_root_project]),
            current_user: current_user)
        end

        expect(recorder.log.grep(/FROM "security_categories"/).size).to eq(1)
        expect(recorder.log.grep(/FROM "security_attributes"/).size).to eq(1)
      end
    end
  end
end
