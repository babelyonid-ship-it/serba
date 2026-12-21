# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Artifact Registry Integration (GraphQL fixtures)', type: :request,
  feature_category: :artifact_registry do
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  base_output_path = 'graphql/packages_and_registries/artifact_registry/integration'

  let_it_be_with_refind(:organization) { create(:organization) }
  let_it_be(:user) { create(:organization_user, organization: organization).user }

  let(:base_url) { 'https://artifact-registry.example.test' }
  let(:slug) { 'resolved-handle' }
  let(:json_headers) { { 'Content-Type' => 'application/json' } }
  let(:repository_url) { "#{base_url}/api/v1/#{slug}/repositories/#{name}" }
  let(:artifact_url) { "#{repository_url}/#{format}/#{family}/#{artifact_id}" }
  let(:artifact_id) { '01937b2e-0000-7000-8000-000000000001' }

  let(:repository_body) do
    {
      'id' => '01937b2e-0000-7000-8000-000000000010',
      'name' => name,
      'format' => format,
      'kind' => 'hosted',
      'visibility' => 'private',
      'artifacts_count' => 3,
      'downloads_count' => 340,
      'size_bytes' => 2048,
      'created_at' => '2026-05-12T09:24:00Z',
      'last_updated_at' => '2026-07-02T11:30:00Z',
      'settings' => {},
      'permissions' => ArtifactRegistry::Permissions::Verdicts::REPOSITORY_ACTIONS.index_with(true)
    }
  end

  let(:variables) do
    { organizationId: organization.to_global_id.to_s, name: name, artifactId: artifact_id }
  end

  include_context 'with a resolved Artifact Registry handle'
  include_context 'with Artifact Registry fixture setup'

  before do
    stub_request(:get, repository_url)
      .with(query: hash_including({}))
      .to_return(status: 200, headers: json_headers, body: repository_body.to_json)
  end

  def record(query_file, extra_variables = {})
    query_path = "packages_and_registries/artifact_registry/graphql/queries/#{query_file}"

    post_graphql(get_graphql_query_as_string(query_path, ee: true),
      current_user: user, variables: variables.merge(extra_variables))

    expect_graphql_errors_to_be_empty
  end

  context 'with a Maven package' do
    let(:name) { 'maven-repository' }
    let(:format) { 'maven' }
    let(:family) { 'packages' }

    before do
      stub_request(:get, artifact_url).to_return(status: 200, headers: json_headers,
        body: { 'id' => artifact_id, 'group_id' => 'com.example.payments', 'artifact_id' => 'payment-core' }.to_json)

      stub_request(:get, "#{artifact_url}/versions").with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers, body: [
          { 'id' => '01937b2e-0000-7000-8000-000000000101', 'version' => '3.2.1',
            'created_at' => '2026-06-10T00:00:00Z' },
          { 'id' => '01937b2e-0000-7000-8000-000000000102', 'version' => '2.0.0',
            'created_at' => '2026-04-02T00:00:00Z' }
        ].to_json)
    end

    it "#{base_output_path}/artifact_maven.query.graphql.json" do
      record('get_artifact.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central_repository, :package, :group_id))
        .to eq('com.example.payments')
    end

    it "#{base_output_path}/artifact_versions_maven.query.graphql.json" do
      record('get_artifact_versions.query.graphql', sort: 'CREATED_AT_DESC', first: 20)

      expect(graphql_data_at(:organization, :artifact_central_repository, :package, :versions, :nodes).size).to eq(2)
    end
  end

  context 'with a container image' do
    let(:name) { 'container-images' }
    let(:format) { 'docker' }
    let(:family) { 'images' }

    before do
      stub_request(:get, artifact_url).to_return(status: 200, headers: json_headers,
        body: { 'id' => artifact_id, 'name' => 'payment-service' }.to_json)

      stub_request(:get, "#{artifact_url}/manifests").with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers, body: [
          { 'id' => '01937b2e-0000-7000-8000-000000000201',
            'digest' => 'sha256:3f2a9c1e7b4d8a6f0c5e2b9d1a7f4c8e6b3d0a9f2c5e8b1d4a7f0c3e6b9d2a5f',
            'media_type' => 'application/vnd.oci.image.index.v1+json', 'size' => 2097152,
            'created_at' => '2026-06-10T00:00:00Z' },
          { 'id' => '01937b2e-0000-7000-8000-000000000202',
            'digest' => 'sha256:9e1d4b7a2c5f8e0b3d6a9c2f5e8b1d4a7c0f3e6b9d2a5c8f1e4b7d0a3c6f9e2b',
            'media_type' => 'application/vnd.oci.image.manifest.v1+json', 'size' => 1048576,
            'created_at' => '2026-04-02T00:00:00Z' }
        ].to_json)
    end

    it "#{base_output_path}/artifact_image.query.graphql.json" do
      record('get_artifact.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central_repository, :image, :name)).to eq('payment-service')
    end

    it "#{base_output_path}/artifact_manifests_image.query.graphql.json" do
      record('get_artifact_manifests.query.graphql', sort: 'CREATED_AT_DESC', includeReferrers: true, first: 20)

      expect(graphql_data_at(:organization, :artifact_central_repository, :image, :manifests, :nodes).size).to eq(2)
    end
  end

  context 'with a package Artifact Registry does not hold' do
    let(:name) { 'maven-releases' }
    let(:format) { 'maven' }
    let(:family) { 'packages' }

    before do
      stub_request(:get, artifact_url).to_return(status: 404, headers: json_headers, body: '{}')
    end

    it "#{base_output_path}/artifact_not_found.query.graphql.json" do
      record('get_artifact.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central_repository, :package)).to be_nil
    end
  end

  context 'with the repositories list and its RPM signing keys' do
    let(:name) { 'rpm-repository' }
    let(:format) { 'rpm' }
    let(:current_organization) { organization }
    let(:list_variables) { { organizationId: organization.to_global_id.to_s } }
    let(:keys_url) { "#{base_url}/api/v1/#{slug}/rpm/signing_keys" }
    let(:namespace_permissions) { ArtifactRegistry::Permissions::Verdicts::NAMESPACE_ACTIONS.index_with(true) }

    let(:default_key_body) do
      { 'id' => '0190a8a8-0000-7000-8000-000000000001', 'name' => 'release-key', 'algorithm' => 'rsa4096',
        'fingerprint' => '0123456789ABCDEF0123456789ABCDEF01234567', 'public_key' => 'armored', 'default' => true,
        'origin' => 'generated', 'repositories_count' => 1, 'created_at' => '2026-11-30T10:00:00Z',
        'created_by' => '1' }
    end

    let(:legacy_key_body) do
      default_key_body.merge('id' => '0190a8a8-0000-7000-8000-000000000003', 'name' => 'legacy-key',
        'algorithm' => 'rsa3072', 'fingerprint' => '89ABCDEF0123456789ABCDEF0123456789ABCDEF', 'default' => false,
        'repositories_count' => 0)
    end

    let(:legacy_key_url) { "#{keys_url}/#{legacy_key_body['id']}" }

    let(:new_key_body) do
      default_key_body.merge('id' => '0190a8a8-0000-7000-8000-000000000002', 'name' => 'new-key',
        'algorithm' => 'rsa3072', 'fingerprint' => 'FEDCBA9876543210FEDCBA9876543210FEDCBA98', 'default' => false,
        'repositories_count' => 0)
    end

    def record_list(file, extra_variables = {})
      path = "packages_and_registries/artifact_registry/graphql/queries/#{file}"

      post_graphql(get_graphql_query_as_string(path, ee: true),
        current_user: user, variables: list_variables.merge(extra_variables))

      expect_graphql_errors_to_be_empty
    end

    def stub_keys(keys)
      stub_request(:get, keys_url).with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers, body: { signing_keys: keys }.to_json)
    end

    def record_mutation(file, input)
      post_graphql(
        get_graphql_query_as_string(
          "packages_and_registries/artifact_registry/graphql/mutations/#{file}", ee: true),
        current_user: user, variables: { input: input })

      expect_graphql_errors_to_be_empty
    end

    it "#{base_output_path}/get_artifact_registry_repositories.query.graphql.json" do
      stub_request(:get, "#{base_url}/api/v1/#{slug}/repositories").with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers,
          body: { 'repositories' => [repository_body],
                  'permissions' => namespace_permissions }.to_json)

      record_list('get_repositories.query.graphql', sort: 'LAST_UPDATED_AT_DESC', first: 20)

      expect(graphql_data_at(:organization, :artifact_central_repositories, :nodes, :name)).to eq([name])
    end

    it "#{base_output_path}/repositories_empty.query.graphql.json" do
      stub_request(:get, "#{base_url}/api/v1/#{slug}/repositories").with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers,
          body: { 'repositories' => [], 'permissions' => namespace_permissions }.to_json)

      record_list('get_repositories.query.graphql', sort: 'LAST_UPDATED_AT_DESC', first: 20)

      expect(graphql_data_at(:organization, :artifact_central_repositories, :nodes)).to be_empty
    end

    it "#{base_output_path}/get_artifact_registry_namespace_statistics.query.graphql.json" do
      stub_request(:get, "#{base_url}/api/v1/#{slug}/statistics")
        .to_return(status: 200, headers: json_headers,
          body: { 'repositories_count' => 1, 'deduplicated_size_bytes' => 2048 }.to_json)

      record_list('get_namespace_statistics.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central, :statistics, :repositories_count)).to eq('1')
    end

    it "#{base_output_path}/get_artifact_registry_suspension.query.graphql.json" do
      record_list('get_artifact_registry_suspension.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central, :status)).to eq('active')
    end

    it "#{base_output_path}/get_artifact_registry_permissions.query.graphql.json" do
      stub_request(:get, "#{base_url}/api/v1/#{slug}/namespace").with(query: { include_permissions: 'true' })
        .to_return(status: 200, headers: json_headers,
          body: { 'slug' => slug, 'created_at' => '2026-07-01T10:00:00Z',
                  'permissions' => namespace_permissions }.to_json)

      record_list('get_registry_permissions.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central, :user_permissions, :create_repository)).to be(true)
    end

    it "#{base_output_path}/get_artifact_registry_permissions_read_only.query.graphql.json" do
      read_only = ArtifactRegistry::Permissions::Verdicts::NAMESPACE_ACTIONS.index_with { |action| action == 'read_repository' }

      stub_request(:get, "#{base_url}/api/v1/#{slug}/namespace").with(query: { include_permissions: 'true' })
        .to_return(status: 200, headers: json_headers,
          body: { 'slug' => slug, 'created_at' => '2026-07-01T10:00:00Z', 'permissions' => read_only }.to_json)

      record_list('get_registry_permissions.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central, :user_permissions, :create_repository)).to be(false)
    end

    it "#{base_output_path}/get_artifact_registry_rpm_signing_keys.query.graphql.json" do
      stub_keys([default_key_body, legacy_key_body])

      record_list('get_rpm_signing_keys.query.graphql', first: 10)

      expect(graphql_data_at(:organization, :artifact_central, :rpm_signing_keys, :nodes, :name))
        .to eq(%w[release-key legacy-key])
    end

    it "#{base_output_path}/rpm_signing_keys_after_create.query.graphql.json" do
      stub_keys([default_key_body, legacy_key_body, new_key_body])

      record_list('get_rpm_signing_keys.query.graphql', first: 10)

      expect(graphql_data_at(:organization, :artifact_central, :rpm_signing_keys, :nodes, :name))
        .to eq(%w[release-key legacy-key new-key])
    end

    it "#{base_output_path}/rpm_signing_keys_after_set_default.query.graphql.json" do
      stub_keys([default_key_body.merge('default' => false), legacy_key_body.merge('default' => true)])

      record_list('get_rpm_signing_keys.query.graphql', first: 10)

      expect(graphql_data_at(:organization, :artifact_central, :rpm_signing_keys, :nodes, :default))
        .to eq([false, true])
    end

    it "#{base_output_path}/rpm_signing_keys_after_delete.query.graphql.json" do
      stub_keys([default_key_body])

      record_list('get_rpm_signing_keys.query.graphql', first: 10)

      expect(graphql_data_at(:organization, :artifact_central, :rpm_signing_keys, :nodes, :name))
        .to eq(['release-key'])
    end

    # The mutation reads the organization from the request, not from its arguments.
    it "#{base_output_path}/create_artifact_registry_rpm_signing_key.mutation.graphql.json",
      :with_current_organization do
      stub_request(:post, keys_url).with(body: { name: 'new-key', algorithm: 'rsa3072' }.to_json)
        .to_return(status: 201, headers: json_headers, body: new_key_body.to_json)

      post_graphql(
        get_graphql_query_as_string(
          'packages_and_registries/artifact_registry/graphql/mutations/create_rpm_signing_key.mutation.graphql',
          ee: true),
        current_user: user, variables: { input: { name: 'new-key', algorithm: 'RSA3072' } })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:create_signing_key, :signing_key, :name)).to eq('new-key')
    end

    it "#{base_output_path}/set_default_artifact_registry_rpm_signing_key.mutation.graphql.json",
      :with_current_organization do
      stub_request(:patch, legacy_key_url).with(body: { default: true }.to_json)
        .to_return(status: 200, headers: json_headers, body: legacy_key_body.merge('default' => true).to_json)

      record_mutation('set_default_rpm_signing_key.mutation.graphql', { id: legacy_key_body['id'] })

      expect(graphql_data_at(:set_default_signing_key, :signing_key, :default)).to be(true)
    end

    it "#{base_output_path}/delete_artifact_registry_rpm_signing_key.mutation.graphql.json",
      :with_current_organization do
      stub_request(:delete, legacy_key_url).to_return(status: 204)

      record_mutation('delete_rpm_signing_key.mutation.graphql', { id: legacy_key_body['id'] })

      expect(graphql_data_at(:delete_signing_key, :deleted)).to be(true)
    end

    context 'with Debian signing keys' do
      let(:debian_keys_url) { "#{base_url}/api/v1/#{slug}/debian/signing_keys" }

      let(:debian_key_body) do
        default_key_body.merge('id' => '0190a8a8-0000-7000-8000-000000000011', 'name' => 'apt-key',
          'fingerprint' => 'ABCDEF0123456789ABCDEF0123456789ABCDEF01', 'repositories_count' => 0)
      end

      let(:old_debian_key_body) do
        debian_key_body.merge('id' => '0190a8a8-0000-7000-8000-000000000013', 'name' => 'old-apt-key',
          'algorithm' => 'rsa3072', 'fingerprint' => '0FEDCBA9876543210FEDCBA9876543210FEDCBA9', 'default' => false)
      end

      let(:old_debian_key_url) { "#{debian_keys_url}/#{old_debian_key_body['id']}" }

      let(:new_debian_key_body) do
        debian_key_body.merge('id' => '0190a8a8-0000-7000-8000-000000000012', 'name' => 'new-apt-key',
          'algorithm' => 'rsa3072', 'fingerprint' => '10FEDCBA9876543210FEDCBA9876543210FEDCBA', 'default' => false)
      end

      def stub_debian_keys(keys)
        stub_request(:get, debian_keys_url).with(query: hash_including({}))
          .to_return(status: 200, headers: json_headers, body: { signing_keys: keys }.to_json)
      end

      it "#{base_output_path}/get_artifact_registry_debian_signing_keys.query.graphql.json" do
        stub_debian_keys([debian_key_body, old_debian_key_body])

        record_list('get_debian_signing_keys.query.graphql', first: 10)

        expect(graphql_data_at(:organization, :artifact_central, :debian_signing_keys, :nodes, :name))
          .to eq(%w[apt-key old-apt-key])
      end

      it "#{base_output_path}/debian_signing_keys_after_create.query.graphql.json" do
        stub_debian_keys([debian_key_body, old_debian_key_body, new_debian_key_body])

        record_list('get_debian_signing_keys.query.graphql', first: 10)

        expect(graphql_data_at(:organization, :artifact_central, :debian_signing_keys, :nodes, :name))
          .to eq(%w[apt-key old-apt-key new-apt-key])
      end

      it "#{base_output_path}/debian_signing_keys_after_set_default.query.graphql.json" do
        stub_debian_keys([debian_key_body.merge('default' => false), old_debian_key_body.merge('default' => true)])

        record_list('get_debian_signing_keys.query.graphql', first: 10)

        expect(graphql_data_at(:organization, :artifact_central, :debian_signing_keys, :nodes, :default))
          .to eq([false, true])
      end

      it "#{base_output_path}/debian_signing_keys_after_delete.query.graphql.json" do
        stub_debian_keys([debian_key_body])

        record_list('get_debian_signing_keys.query.graphql', first: 10)

        expect(graphql_data_at(:organization, :artifact_central, :debian_signing_keys, :nodes, :name))
          .to eq(['apt-key'])
      end

      it "#{base_output_path}/create_artifact_registry_debian_signing_key.mutation.graphql.json",
        :with_current_organization do
        stub_request(:post, debian_keys_url).with(body: { name: 'new-apt-key', algorithm: 'rsa3072' }.to_json)
          .to_return(status: 201, headers: json_headers, body: new_debian_key_body.to_json)

        record_mutation('create_debian_signing_key.mutation.graphql', { name: 'new-apt-key', algorithm: 'RSA3072' })

        expect(graphql_data_at(:create_signing_key, :signing_key, :name)).to eq('new-apt-key')
      end

      it "#{base_output_path}/set_default_artifact_registry_debian_signing_key.mutation.graphql.json",
        :with_current_organization do
        stub_request(:patch, old_debian_key_url).with(body: { default: true }.to_json)
          .to_return(status: 200, headers: json_headers, body: old_debian_key_body.merge('default' => true).to_json)

        record_mutation('set_default_debian_signing_key.mutation.graphql', { id: old_debian_key_body['id'] })

        expect(graphql_data_at(:set_default_signing_key, :signing_key, :default)).to be(true)
      end

      it "#{base_output_path}/delete_artifact_registry_debian_signing_key.mutation.graphql.json",
        :with_current_organization do
        stub_request(:delete, old_debian_key_url).to_return(status: 204)

        record_mutation('delete_debian_signing_key.mutation.graphql', { id: old_debian_key_body['id'] })

        expect(graphql_data_at(:delete_signing_key, :deleted)).to be(true)
      end
    end
  end

  context 'with the access of a repository', :with_current_organization do
    let_it_be(:member) { create(:user, name: 'Vic Viewer', username: 'vic-viewer', organizations: [organization]) }
    let_it_be(:paged_member) do
      create(:user, name: 'Pat Paged', username: 'pat-paged', organizations: [organization])
    end

    let_it_be(:candidate) do
      create(:user, name: 'Casey Candidate', username: 'casey-candidate', organizations: [organization])
    end

    let(:name) { 'maven-releases' }
    let(:format) { 'maven' }
    let(:current_organization) { organization }
    let(:repository_id) { repository_body['id'] }
    let(:repository_variables) { { organizationId: organization.to_global_id.to_s, name: name } }
    let(:role_assignments_variables) { { resourceId: repository_id, first: 100 } }

    let(:role_assignments) { [role_assignment(user, :artifact_admin), role_assignment(member, :artifact_viewer)] }
    let(:role_assignments_result) do
      ServiceResponse.success(payload: { role_assignments: role_assignments, next_page_token: '' })
    end

    let(:inherited_roles_result) { ServiceResponse.success(payload: { inherited_roles: {} }) }
    let(:current_user_access) { { retains_access: false, remains_admin: false, can_read_inherited_roles: false } }

    before do
      allow_next_instances_of(::ArtifactRegistry::LookupRoleAssignmentsService, nil) do |service|
        allow(service).to receive(:execute).and_return(role_assignments_result)
      end
      allow_next_instances_of(::ArtifactRegistry::LookupInheritedRolesService, nil) do |service|
        allow(service).to receive(:execute).and_return(inherited_roles_result)
      end
      allow_next_instance_of(::ArtifactRegistry::CurrentUserAccessService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: current_user_access))
      end
    end

    def role_assignment(assignee, role)
      ::Gitlab::Iam::Relationships::V1::Relationship.new(
        subject: ::Gitlab::Iam::Relationships::V1::Subject.new(
          identity: ::Gitlab::Iam::Relationships::V1::Identity.new(local_id: assignee.id.to_s)
        ),
        object: ::Gitlab::Iam::Relationships::V1::Object.new(id: repository_id),
        kind: :KIND_ASSIGNMENT,
        role: ::Gitlab::Iam::Relationships::V1::Role.new(id: ::ArtifactRegistry::Roles.uuid_for(role))
      )
    end

    def record_query(file, variables, allow_errors: false)
      query_path = "packages_and_registries/artifact_registry/graphql/queries/#{file}"

      post_graphql(get_graphql_query_as_string(query_path, ee: true), current_user: user, variables: variables)

      expect_graphql_errors_to_be_empty unless allow_errors
    end

    def record_mutation(file, input)
      mutation_path = "packages_and_registries/artifact_registry/graphql/mutations/#{file}"

      post_graphql(get_graphql_query_as_string(mutation_path, ee: true),
        current_user: user, variables: { input: input })

      expect_graphql_errors_to_be_empty
    end

    def record_role_assignments(after: nil, allow_errors: false)
      record_query('get_repository_role_assignments.query.graphql',
        role_assignments_variables.merge(after: after).compact, allow_errors: allow_errors)
    end

    def role_assignment_names
      graphql_data_at(:artifact_central_role_assignments, :nodes).map { |node| node.dig('assignee', 'name') }
    end

    def first_error_code
      graphql_errors.first.dig('extensions', 'code')
    end

    it "#{base_output_path}/get_artifact_registry_repository_detail.query.graphql.json" do
      record_query('get_repository_detail.query.graphql', repository_variables)

      expect(graphql_data_at(:organization, :artifact_central_repository, :user_permissions, :read_role_assignment))
        .to be(true)
    end

    it "#{base_output_path}/get_artifact_registry_repository_statistics.query.graphql.json" do
      stub_request(:get, "#{repository_url}/statistics")
        .to_return(status: 200, headers: json_headers, body: { 'packages_count' => 0 }.to_json)

      record_query('get_repository_statistics.query.graphql', repository_variables)

      expect(graphql_data_at(:organization, :artifact_central_repository, :statistics)).to be_present
    end

    it "#{base_output_path}/get_artifact_registry_repository_packages.query.graphql.json" do
      stub_request(:get, "#{repository_url}/#{format}/packages").with(query: hash_including({}))
        .to_return(status: 200, headers: json_headers, body: [].to_json)

      record_query('get_repository_packages.query.graphql', repository_variables.merge(first: 20))

      expect(graphql_data_at(:organization, :artifact_central_repository, :packages, :nodes)).to eq([])
    end

    it "#{base_output_path}/get_artifact_registry_repository_current_user_access.query.graphql.json" do
      record_query('get_repository_current_user_access.query.graphql', repository_variables)

      expect(graphql_data_at(:organization, :artifact_central_repository, :current_user_access, :retains_access))
        .to be(false)
    end

    context 'when the viewer keeps access through an inherited role' do
      let(:current_user_access) { { retains_access: true, remains_admin: false, can_read_inherited_roles: false } }

      it "#{base_output_path}/current_user_access_retained.query.graphql.json" do
        record_query('get_repository_current_user_access.query.graphql', repository_variables)

        expect(graphql_data_at(:organization, :artifact_central_repository, :current_user_access, :retains_access))
          .to be(true)
      end
    end

    context "when the viewer can read other members' inherited roles" do
      let(:current_user_access) { { retains_access: true, remains_admin: true, can_read_inherited_roles: true } }

      it "#{base_output_path}/current_user_access_reads_inherited_roles.query.graphql.json" do
        record_query('get_repository_current_user_access.query.graphql', repository_variables)

        expect(graphql_data_at(:organization, :artifact_central_repository, :current_user_access,
          :can_read_inherited_roles)).to be(true)
      end
    end

    it "#{base_output_path}/get_artifact_registry_repository_role_assignments.query.graphql.json" do
      record_role_assignments

      expect(role_assignment_names).to eq([user.name, 'Vic Viewer'])
    end

    context 'when a namespace admin reads the inherited roles' do
      let(:inherited_roles_result) do
        ServiceResponse.success(payload: { inherited_roles: {
          user.id.to_s => :artifact_admin, member.id.to_s => :artifact_manager
        } })
      end

      it "#{base_output_path}/role_assignments_with_inherited_roles.query.graphql.json" do
        record_role_assignments

        expect(graphql_data_at(:artifact_central_role_assignments, :nodes, :inherited_role))
          .to eq(%w[ARTIFACT_ADMIN ARTIFACT_MANAGER])
      end
    end

    context 'when a viewer with an inherited role reads the inherited roles' do
      let(:inherited_roles_result) do
        ServiceResponse.success(payload: { inherited_roles: { user.id.to_s => :artifact_viewer } })
      end

      it "#{base_output_path}/role_assignments_own_inherited_role.query.graphql.json" do
        record_role_assignments

        expect(graphql_data_at(:artifact_central_role_assignments, :nodes, :inherited_role))
          .to eq(['ARTIFACT_VIEWER', nil])
      end
    end

    context 'when the inherited roles cannot be read' do
      let(:inherited_roles_result) do
        ServiceResponse.error(message: 'The Artifact Registry service is unavailable.', reason: :unavailable)
      end

      it "#{base_output_path}/role_assignments_inherited_role_error.query.graphql.json", :aggregate_failures do
        record_role_assignments(allow_errors: true)

        expect(role_assignment_names).to eq([user.name, 'Vic Viewer'])
        expect(first_error_code).to eq('unavailable')
        expect(graphql_errors.first['path'].last).to eq('inheritedRole')
      end
    end

    context 'when the viewer may not read the members' do
      let(:role_assignments_result) do
        ServiceResponse.error(message: 'You do not have permission.', reason: :permission_denied)
      end

      it "#{base_output_path}/role_assignments_denied.query.graphql.json" do
        record_role_assignments(allow_errors: true)

        expect(first_error_code).to eq('denied')
      end
    end

    context 'when IAM is unavailable' do
      let(:role_assignments_result) do
        ServiceResponse.error(message: 'The Artifact Registry service is unavailable.', reason: :unavailable)
      end

      it "#{base_output_path}/role_assignments_unavailable.query.graphql.json" do
        record_role_assignments(allow_errors: true)

        expect(first_error_code).to eq('unavailable')
      end
    end

    context 'when the repository has no direct members' do
      let(:role_assignments) { [] }

      it "#{base_output_path}/role_assignments_empty.query.graphql.json" do
        record_role_assignments

        expect(role_assignment_names).to eq([])
      end
    end

    context 'when the member was removed' do
      let(:role_assignments) { [role_assignment(user, :artifact_admin)] }

      it "#{base_output_path}/role_assignments_after_revoke.query.graphql.json" do
        record_role_assignments

        expect(role_assignment_names).to eq([user.name])
      end
    end

    context 'when a candidate was added' do
      let(:role_assignments) do
        [
          role_assignment(user, :artifact_admin),
          role_assignment(member, :artifact_viewer),
          role_assignment(candidate, :artifact_viewer)
        ]
      end

      it "#{base_output_path}/role_assignments_after_grant.query.graphql.json" do
        record_role_assignments

        expect(role_assignment_names).to eq([user.name, 'Vic Viewer', 'Casey Candidate'])
      end
    end

    context 'when the members span two pages' do
      let(:role_assignments_result) do
        ServiceResponse.success(payload: { role_assignments: role_assignments, next_page_token: 'page-2' })
      end

      it "#{base_output_path}/role_assignments_first_page.query.graphql.json" do
        record_role_assignments

        expect(graphql_data_at(:artifact_central_role_assignments, :page_info))
          .to include('hasNextPage' => true, 'endCursor' => 'page-2')
      end
    end

    context 'when the second page is read' do
      let(:role_assignments) { [role_assignment(paged_member, :artifact_contributor)] }

      it "#{base_output_path}/role_assignments_second_page.query.graphql.json" do
        record_role_assignments(after: 'page-2')

        expect(role_assignment_names).to eq(['Pat Paged'])
      end
    end

    it "#{base_output_path}/get_artifact_registry_repository_assignable_users.query.graphql.json" do
      allow_next_instance_of(::ArtifactRegistry::AssignableUsersService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
          organization_users: Organizations::OrganizationUser.where(user: candidate).to_a, next_cursor_id: nil
        }))
      end

      record_query('get_repository_assignable_users.query.graphql',
        repository_variables.merge(search: 'casey', first: 20))

      expect(graphql_data_at(:organization, :artifact_central_repository, :assignable_users, :nodes, :user, :name))
        .to eq(['Casey Candidate'])
    end

    it "#{base_output_path}/revoke_artifact_registry_repository_role.mutation.graphql.json" do
      allow_next_instance_of(::ArtifactRegistry::RevokeRoleAssignmentsService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.success)
      end

      record_mutation('revoke_repository_role.mutation.graphql',
        { assigneeId: member.to_global_id.to_s, resourceId: repository_id })

      expect(graphql_data_at(:revoke_role, :errors)).to eq([])
    end

    it "#{base_output_path}/revoke_role_errors.mutation.graphql.json" do
      allow_next_instance_of(::ArtifactRegistry::RevokeRoleAssignmentsService) do |service|
        allow(service).to receive(:execute)
          .and_return(ServiceResponse.error(message: 'The Artifact Registry service is unavailable.'))
      end

      record_mutation('revoke_repository_role.mutation.graphql',
        { assigneeId: member.to_global_id.to_s, resourceId: repository_id })

      expect(graphql_data_at(:revoke_role, :errors)).to eq(['The Artifact Registry service is unavailable.'])
    end

    it "#{base_output_path}/grant_artifact_registry_repository_role.mutation.graphql.json" do
      allow_next_instance_of(::ArtifactRegistry::GrantRoleAssignmentsService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: { granted_role_count: 1 }))
      end

      record_mutation('grant_repository_role.mutation.graphql',
        { assigneeId: member.to_global_id.to_s, resourceId: repository_id, role: 'ARTIFACT_MANAGER' })

      expect(graphql_data_at(:grant_role, :errors)).to eq([])
    end

    it "#{base_output_path}/bulk_grant_artifact_registry_repository_roles.mutation.graphql.json" do
      allow_next_instance_of(::ArtifactRegistry::GrantRoleAssignmentsService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: { granted_role_count: 1 }))
      end

      record_mutation('bulk_grant_repository_roles.mutation.graphql', { assignments: [
        { assigneeId: candidate.to_global_id.to_s, resourceId: repository_id, role: 'ARTIFACT_VIEWER' }
      ] })

      expect(graphql_data_at(:bulk_grant_roles, :errors)).to eq([])
    end
  end

  context 'with the Artifact Central trial', :saas, :with_current_organization do
    let_it_be(:trial_group) { create(:group, organization: organization) }
    let_it_be(:owner) { create(:organization_owner, organization: organization).user }

    let(:name) { 'maven-repository' }
    let(:format) { 'maven' }
    let(:current_organization) { organization }
    let(:client) { Gitlab::SubscriptionPortal::Client }
    let(:eligible_trial) do
      Gitlab::SubscriptionPortal::ProductTrialResponse.new(
        state: :trial_eligible, offer_duration_days: 30, offer_credits: 300.0
      )
    end

    let(:active_trial) do
      Gitlab::SubscriptionPortal::ProductTrialResponse.new(
        state: :trial, trial_expires_at: Time.utc(2027, 1, 9, 23, 59, 59), credits_remaining: 300.0,
        credits_total: 300.0
      )
    end

    before do
      allow(client).to receive(:product_trial).and_return(eligible_trial)
    end

    def record_trial(file)
      post_graphql(
        get_graphql_query_as_string("packages_and_registries/artifact_registry/graphql/#{file}", ee: true),
        current_user: owner, variables: { organizationId: organization.to_global_id.to_s })

      expect_graphql_errors_to_be_empty
    end

    it "#{base_output_path}/get_artifact_registry.query.graphql.json" do
      stub_request(:get, "#{base_url}/api/v1/#{slug}/statistics")
        .to_return(status: 200, headers: json_headers,
          body: { 'repositories_count' => 1, 'deduplicated_size_bytes' => 2048 }.to_json)

      record_trial('queries/get_artifact_registry.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central, :status)).to eq('active')
    end

    it "#{base_output_path}/get_artifact_registry_trial.query.graphql.json" do
      record_trial('queries/get_artifact_registry_trial.query.graphql')

      expect(graphql_data_at(:organization, :user_permissions, :start_artifact_central_trial)).to be(true)
      expect(graphql_data_at(:organization, :artifact_central_trial, :state)).to eq('ELIGIBLE')
    end

    it "#{base_output_path}/trial_after_start.query.graphql.json" do
      allow(client).to receive(:product_trial).and_return(active_trial)

      record_trial('queries/get_artifact_registry_trial.query.graphql')

      expect(graphql_data_at(:organization, :artifact_central_trial, :state)).to eq('ACTIVE')
    end

    it "#{base_output_path}/start_artifact_registry_trial.mutation.graphql.json" do
      allow(client).to receive_messages(
        start_product_trial: Gitlab::SubscriptionPortal::StartProductTrialResponse.new(success: true),
        product_trial: active_trial,
        expire_product_trial_cache: nil
      )

      post_graphql(
        get_graphql_query_as_string(
          'packages_and_registries/artifact_registry/graphql/mutations/start_artifact_registry_trial.mutation.graphql',
          ee: true),
        current_user: owner)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:artifact_central_start_trial, :errors)).to eq([])
    end

    context 'when only an instance administrator can start the trial', saas: false do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
        create_current_license(cloud_licensing_enabled: true)
        stub_application_setting(uuid: 'instance-uuid')
      end

      it "#{base_output_path}/trial_cannot_start.query.graphql.json" do
        record_trial('queries/get_artifact_registry_trial.query.graphql')

        expect(graphql_data_at(:organization, :user_permissions, :start_artifact_central_trial)).to be(false)
        expect(graphql_data_at(:organization, :artifact_central_trial, :state)).to eq('ELIGIBLE')
      end
    end
  end
end
