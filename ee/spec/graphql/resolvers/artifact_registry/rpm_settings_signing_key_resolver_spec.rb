# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::ArtifactRegistry::RpmSettingsSigningKeyResolver, :with_current_organization,
  feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }

  let(:settings) { { 'signing_key_id' => 'key-a', 'secondary_signing_key_id' => 'key-b' } }
  let(:presented_settings) { ArtifactRegistry::RpmSettingsPresenter.new(settings, organization: current_organization) }

  let(:client) { instance_double(ArtifactRegistry::Client) }
  let(:slug) { 'acme' }
  let(:registry) { ArtifactRegistry::NamespaceMapping::Registry.new(slug: slug, status: 'active') }
  let(:mapping) { instance_double(ArtifactRegistry::NamespaceMapping, registry: registry) }

  before do
    allow(current_organization).to receive(:artifact_registry_client)
      .with(current_user: current_user).and_return(client)
    allow(current_organization).to receive(:artifact_registry_namespace_mapping).and_return(mapping)
    allow(client).to receive(:rpm_signing_key) do |id:, **|
      ArtifactRegistry::SigningKey.new('id' => id, 'public_key' => "public-#{id}")
    end
  end

  def resolve_key(resolver_class = described_class)
    resolve(
      resolver_class,
      obj: presented_settings,
      ctx: { current_user: current_user, skip_type_authorization: [:read_artifact_central] }
    )
  end

  it 'limits each field to one resolution per operation', :aggregate_failures do
    [described_class, Resolvers::ArtifactRegistry::RpmSettingsSecondarySigningKeyResolver].each do |resolver_class|
      expect(resolver_class.extensions).to include({ ::Gitlab::Graphql::Limit::FieldCallCount => { limit: 1 } })
    end
  end

  it 'reads the signing key by the id the settings name, as the current user', :aggregate_failures do
    expect(resolve_key).to have_attributes(id: 'key-a', public_key: 'public-key-a')
    expect(client).to have_received(:rpm_signing_key).once.with(slug: slug, id: 'key-a')
  end

  it 'reads the secondary key through the secondary resolver', :aggregate_failures do
    expect(resolve_key(Resolvers::ArtifactRegistry::RpmSettingsSecondarySigningKeyResolver))
      .to have_attributes(id: 'key-b', public_key: 'public-key-b')
    expect(client).to have_received(:rpm_signing_key).once.with(slug: slug, id: 'key-b')
  end

  context 'when the settings name no key' do
    let(:settings) { { 'signing_key_id' => '' } }

    it 'returns null without resolving the slug or reading', :aggregate_failures do
      expect(resolve_key).to be_nil
      expect(resolve_key(Resolvers::ArtifactRegistry::RpmSettingsSecondarySigningKeyResolver)).to be_nil
      expect(current_organization).not_to have_received(:artifact_registry_namespace_mapping)
      expect(client).not_to have_received(:rpm_signing_key)
    end
  end

  context 'when the registry is not resolved' do
    let(:registry) { ArtifactRegistry::NamespaceMapping::ResolutionFailure.new }

    it 'returns null without a read', :aggregate_failures do
      expect(resolve_key).to be_nil
      expect(client).not_to have_received(:rpm_signing_key)
    end
  end

  context 'when Artifact Registry is unavailable' do
    before do
      allow(client).to receive(:rpm_signing_key)
        .and_raise(ArtifactRegistry::Client::UnavailableError.new('down', status: 503))
    end

    it 'returns null rather than a top-level error' do
      expect(resolve_key).to be_nil
    end
  end
end
