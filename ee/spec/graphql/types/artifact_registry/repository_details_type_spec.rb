# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralRepositoryDetails'], :aggregate_failures, feature_category: :artifact_registry do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralRepositoryDetails') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes every parent field plus the single-artifact fields and the artifact connections' do
    is_expected.to have_graphql_fields(
      :id, :name, :format, :kind, :visibility, :artifacts_count, :downloads_count, :size_bytes,
      :created_at, :created_by, :updated_by, :last_updated_at, :description, :settings, :rpm_settings,
      :debian_settings, :user_permissions, :artifact_filters, :package, :image, :version, :manifest,
      :packages, :images, :upstream_repositories, :statistics,
      :current_user_access, :assignable_users
    )
  end

  # Being unrelated types is what makes the fan-out unreachable rather than merely discouraged,
  # so it is asserted rather than left to a reader of the class definition.
  it 'is a distinct schema type from the list type, sharing no interface with it' do
    expect(described_class).not_to eq(GitlabSchema.types['ArtifactCentralRepository'])
    expect(described_class.interfaces).to be_empty
    expect(GitlabSchema.types['ArtifactCentralRepository'].fields).not_to have_key('packages')
    expect(GitlabSchema.types['ArtifactCentralRepository'].fields).not_to have_key('images')
    expect(GitlabSchema.types['ArtifactCentralRepository'].fields).not_to have_key('statistics')
  end

  describe 'the artifact connections' do
    where(:field_name, :type_name, :resolver, :filters) do
      'packages' | 'ArtifactCentralPackageConnection' | ::Resolvers::ArtifactRegistry::PackagesResolver |
        %w[search createdAfter createdBefore lastDownloadedBefore sizeMin sizeMax]
      'images'   | 'ArtifactCentralImageConnection'   | ::Resolvers::ArtifactRegistry::ImagesResolver   |
        %w[search createdAfter createdBefore lastDownloadedBefore]
    end

    with_them do
      let(:field) { described_class.fields[field_name] }

      it 'is the declared connection type, nullable, keyset-only, capped at 20, and budgeted',
        :aggregate_failures do
        expect(field.type.unwrap.graphql_name).to eq(type_name)
        expect(field.type).to be_nullable
        expect(field.arguments.keys).to contain_exactly('first', 'last', 'before', 'after', *filters)
        # `ArtifactRegistry::PaginatesLists` reads `max_page_size` off the field to cap `limit`.
        expect(field.max_page_size).to eq(20)
        expect(field.resolver).to eq(resolver)
        expect(field.description).to include('once per operation')
      end
    end
  end

  describe 'the single-artifact fields' do
    where(:field_name, :type_name, :resolver) do
      'package' | 'ArtifactCentralPackageDetails' | ::Resolvers::ArtifactRegistry::PackageResolver
      'image'   | 'ArtifactCentralImage'          | ::Resolvers::ArtifactRegistry::ImageResolver
    end

    with_them do
      let(:field) { described_class.fields[field_name] }

      it 'is the declared type, nullable, takes the AR ID alone, and is budgeted', :aggregate_failures do
        expect(field.type.unwrap.graphql_name).to eq(type_name)
        expect(field.type).to be_nullable
        expect(field.arguments.keys).to contain_exactly('id')
        expect(field.resolver).to eq(resolver)
        expect(field.description).to include('once per operation')
      end
    end
  end

  describe 'the version field' do
    # Sits outside the single-artifact table above: it takes the package ID alongside the version
    # ID, so its argument set is not the lone `id` that table pins.
    let(:field) { described_class.fields['version'] }

    it 'is the version detail type, nullable, takes both IDs, and is budgeted', :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralVersionDetails')
      expect(field.type).to be_nullable
      expect(field.arguments.keys).to contain_exactly('id', 'artifactId')
      expect(field.resolver).to eq(::Resolvers::ArtifactRegistry::VersionResolver)
      expect(field.description).to include('once per operation')
    end
  end

  describe 'the manifest field' do
    # Sits outside the single-artifact table above: like `version` it takes two arguments -- the
    # image ID alongside the digest -- so its argument set is not the lone `id` that table pins.
    let(:field) { described_class.fields['manifest'] }

    it 'is the manifest detail type, nullable, takes both the image ID and the digest, and is budgeted',
      :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralManifestDetails')
      expect(field.type).to be_nullable
      expect(field.arguments.keys).to contain_exactly('artifactId', 'digest')
      expect(field.resolver).to eq(::Resolvers::ArtifactRegistry::ManifestResolver)
      expect(field.description).to include('once per operation')
    end

    # Both arguments are required, and GraphQL implements experiment through the deprecation
    # mechanism, which cannot apply to a required argument, so neither carries an experiment marker
    # (matching the sibling single-artifact resolvers).
    it 'leaves the required arguments unmarked, since a required argument cannot be experiment',
      :aggregate_failures do
      expect(field.arguments.values)
        .to all(have_attributes(deprecation_reason: nil))
    end
  end

  describe 'the upstream list field' do
    let(:field) { described_class.fields['upstreamRepositories'] }

    it 'is the association list type, nullable, and budgeted', :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralUpstreamRepositoryAssociation')
      expect(field.type).to be_nullable
      expect(field.type.list?).to be(true)
      expect(field.resolver).to eq(::Resolvers::ArtifactRegistry::UpstreamRepositoriesResolver)
      expect(field.description).to include('once per operation')
    end
  end

  describe 'the statistics field' do
    let(:field) { described_class.fields['statistics'] }

    it 'is the repository statistics type, nullable, experiment since 19.5, and budgeted', :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralRepositoryStatistics')
      expect(field.type).to be_nullable
      expect(field.type.list?).to be(false)
      expect(field.resolver).to eq(::Resolvers::ArtifactRegistry::RepositoryStatisticsResolver)
      expect(field.deprecation_reason).to include('Introduced in GitLab 19.5')
      expect(field.description).to include('once per operation')
    end
  end

  describe 'the rpmSettings field' do
    let_it_be(:organization) { create(:organization) }

    let(:field) { described_class.fields['rpmSettings'] }
    let(:signing_keys) { { 'signing_key_id' => 'key-a', 'signing_key_fingerprint' => 'A' * 40 } }
    let(:ctx) { { current_organization: organization, skip_type_authorization: [:read_artifact_central] } }

    def repository(format:, kind: 'hosted')
      ArtifactRegistry::RepositoryPresenter.new(
        ArtifactRegistry::Repository.new('format' => format, 'kind' => kind, 'settings' => signing_keys),
        organization: organization
      )
    end

    before do
      stub_feature_flags(artifact_registry_go_debian_rpm: organization)
    end

    it 'is the details settings type, so only this type can select the public keys', :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralRpmSettingsDetails')
      expect(field.type).to be_nullable
      expect(GitlabSchema.types['ArtifactCentralRepository'].fields['rpmSettings'].type.unwrap.graphql_name)
        .to eq('ArtifactCentralRpmSettings')
    end

    it 'wraps the settings of a hosted RPM repository in a presenter bound to the organization' do
      expect(resolve_field(:rpm_settings, repository(format: 'rpm'), ctx: ctx)).to have_attributes(
        class: ArtifactRegistry::RpmSettingsPresenter, organization: organization, signing_key_id: 'key-a'
      )
    end

    it 'returns null for a repository that is not a hosted RPM one', :aggregate_failures do
      expect(resolve_field(:rpm_settings, repository(format: 'debian'), ctx: ctx)).to be_nil
      expect(resolve_field(:rpm_settings, repository(format: 'rpm', kind: 'remote'), ctx: ctx)).to be_nil
    end
  end

  it 'marks every field experiment ahead of general availability' do
    expect(described_class.fields.values)
      .to all(have_attributes(deprecation_reason: a_string_including('Status: Experiment.')))
  end
end
