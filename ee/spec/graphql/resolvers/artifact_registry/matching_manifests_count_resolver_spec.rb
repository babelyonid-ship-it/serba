# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::ArtifactRegistry::MatchingManifestsCountResolver, feature_category: :artifact_registry do
  include GraphqlHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:current_user) { create(:organization_user, organization: organization).user }

  let(:repository_name) { 'container-images' }
  let(:image_id) { 'a1b2c3d4-0000-0000-0000-000000000000' }
  let(:repository) { ArtifactRegistry::Repository.new('name' => repository_name, 'format' => 'docker') }
  let(:presented_repository) { ArtifactRegistry::RepositoryPresenter.new(repository, organization: organization) }
  let(:image) { ArtifactRegistry::Image.new('id' => image_id) }
  let(:presented_artifact) { ArtifactRegistry::ArtifactPresenter.new(image, repository: presented_repository) }
  let(:list_count) { ArtifactRegistry::ListCount.new('count' => 42, 'has_more' => false) }
  let(:client) { instance_double(ArtifactRegistry::Client, manifests_count: list_count) }
  let(:slug) { 'resolved-handle' }
  let(:registry) { ArtifactRegistry::NamespaceMapping::Registry.new(slug: slug, status: 'active') }
  let(:mapping) { instance_double(ArtifactRegistry::NamespaceMapping, registry: registry) }
  let(:args) { {} }

  before do
    allow(organization).to receive(:artifact_registry_client).with(current_user: current_user).and_return(client)
    allow(organization).to receive(:artifact_registry_namespace_mapping).and_return(mapping)
  end

  subject(:resolve_count) do
    resolve(
      described_class,
      obj: presented_artifact,
      args: args,
      ctx: { current_user: current_user, skip_type_authorization: [:read_artifact_central] }
    )
  end

  it 'limits the field to one resolution per operation' do
    expect(described_class.extensions).to include({ ::Gitlab::Graphql::Limit::FieldCallCount => { limit: 1 } })
  end

  it 'counts the manifests of the image through the organization the presenter carries', :aggregate_failures do
    expect(resolve_count).to eq(list_count)
    expect(client).to have_received(:manifests_count).with(
      slug: slug, repository_name: repository_name, format: 'docker', image_id: image_id,
      include_referrers: false, include_children: true
    )
  end

  context 'with filters' do
    let(:created_before) { Time.utc(2026, 11, 27) }
    let(:args) { { include_referrers: true, created_before: created_before } }

    it 'forwards them to the client', :aggregate_failures do
      resolve_count

      expect(client).to have_received(:manifests_count)
        .with(hash_including(include_referrers: true, created_before: created_before))
    end
  end

  context 'when Artifact Registry is unavailable' do
    before do
      allow(client).to receive(:manifests_count)
        .and_raise(ArtifactRegistry::Client::UnavailableError.new('down', status: 503))
    end

    it 'resolves null rather than a top-level error' do
      expect(resolve_count).to be_nil
    end
  end

  context 'when the client fails in an unexpected way' do
    let(:error) { ArtifactRegistry::Client::ApiError.new('unexpected', status: 400, request_id: 'req-1') }

    before do
      allow(client).to receive(:manifests_count).and_raise(error)
    end

    it 'resolves null and tracks the error', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:log_exception).with(error, request_id: 'req-1')

      expect(resolve_count).to be_nil
    end
  end
end
