# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).apiFuzzingCiConfiguration', feature_category: :fuzz_testing do
  include GraphqlHelpers
  include StubRequests

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group, developers: user) }

  let_it_be(:query) do
    %(
      query {
        project(fullPath: "#{project.full_path}") {
          apiFuzzingCiConfiguration {
            scanModes
            scanProfiles {
              name
              description
              yaml
            }
          }
        }
      }
    )
  end

  let_it_be(:profiles_yaml) do
    YAML.dump(
      Profiles: [
        { Name: 'Quick-10' }
      ]
    )
  end

  before do
    stub_full_request(
      ::AppSec::Fuzzing::API::CiConfiguration::PROFILES_DEFINITION_FILE
    ).to_return(body: profiles_yaml)
  end

  context 'when the user can read the security configuration of the project' do
    before do
      stub_licensed_features(security_dashboard: true)
    end

    it 'returns scan modes and scan profiles' do
      post_graphql(query, current_user: user)

      expect(response).to have_gitlab_http_status(:ok)

      fuzzing_config = graphql_data.dig('project', 'apiFuzzingCiConfiguration')
      modes = fuzzing_config['scanModes']
      profiles = fuzzing_config['scanProfiles']
      expect(modes).to contain_exactly('HAR', 'OPENAPI', 'POSTMAN')
      expect(profiles).to contain_exactly({
        'name' => 'Quick-10',
        'description' => 'Fuzzing 10 times per parameter',
        'yaml' => "---\nName: Quick-10\n"
      })
    end
  end

  context 'when the user is an auditor' do
    let_it_be(:auditor) { create(:auditor) }

    before do
      stub_licensed_features(security_dashboard: true)
    end

    it 'returns scan modes', :aggregate_failures do
      post_graphql(query, current_user: auditor)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :api_fuzzing_ci_configuration, :scan_modes))
        .to contain_exactly('HAR', 'OPENAPI', 'POSTMAN')
    end
  end

  context 'when the user can read vulnerabilities but not the security configuration' do
    let_it_be(:custom_role_user) { create(:user) }

    before_all do
      member_role = create(:member_role, :guest, :read_vulnerability, namespace: group)
      create(:group_member, :guest, user: custom_role_user, source: group, member_role: member_role)
    end

    before do
      stub_licensed_features(security_dashboard: true, custom_roles: true)
    end

    it 'returns nil', :aggregate_failures do
      post_graphql(query, current_user: custom_role_user)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :api_fuzzing_ci_configuration)).to be_nil
    end
  end

  context 'when the user cannot read the security configuration of the project' do
    let_it_be(:reporter) { create(:user, reporter_of: project) }

    before do
      stub_licensed_features(security_dashboard: true)
    end

    it 'returns nil', :aggregate_failures do
      post_graphql(query, current_user: reporter)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :api_fuzzing_ci_configuration)).to be_nil
    end
  end

  context 'when the security dashboard is not licensed' do
    before do
      stub_licensed_features(security_dashboard: false)
    end

    it 'returns nil' do
      post_graphql(query, current_user: user)

      expect(response).to have_gitlab_http_status(:ok)

      fuzzing_config = graphql_data.dig('project', 'apiFuzzingCiConfiguration')
      expect(fuzzing_config).to be_nil
    end
  end

  context 'when authenticated with a granular personal access token' do
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    before do
      stub_licensed_features(security_dashboard: true)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_security_configuration] do
      let(:skipped_data_path) { %i[project api_fuzzing_ci_configuration scan_modes] }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field',
      [:read_project, :read_vulnerability] do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project api_fuzzing_ci_configuration] }
    end

    context 'with read_project and read_security_configuration' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_security_configuration].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns scan modes and scan profiles', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :api_fuzzing_ci_configuration, :scan_modes))
          .to contain_exactly('HAR', 'OPENAPI', 'POSTMAN')
        expect(graphql_data_at(:project, :api_fuzzing_ci_configuration, :scan_profiles, :name))
          .to contain_exactly('Quick-10')
      end
    end
  end
end
