# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralRpmSettingsDetails'], feature_category: :artifact_registry do
  include GraphqlHelpers

  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralRpmSettingsDetails') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes the key ids and fingerprints of the list type, plus both signing keys' do
    is_expected.to have_graphql_fields(
      :signing_key_id, :signing_key_fingerprint, :secondary_signing_key_id, :secondary_signing_key_fingerprint,
      :signing_key, :secondary_signing_key
    )
  end

  it 'is a distinct schema type from the list type, sharing no interface with it', :aggregate_failures do
    expect(described_class).not_to eq(GitlabSchema.types['ArtifactCentralRpmSettings'])
    expect(described_class.interfaces).to be_empty
  end

  it 'resolves each signing key as the namespace key type, through its own resolver', :aggregate_failures do
    {
      'signingKey' => Resolvers::ArtifactRegistry::RpmSettingsSigningKeyResolver,
      'secondarySigningKey' => Resolvers::ArtifactRegistry::RpmSettingsSecondarySigningKeyResolver
    }.each do |name, resolver|
      field = described_class.fields[name]

      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralRpmSigningKey')
      expect(field.type).to be_nullable
      expect(field.resolver).to eq(resolver)
    end
  end

  it 'marks every field experiment ahead of general availability' do
    expect(described_class.fields.values)
      .to all(have_attributes(deprecation_reason: a_string_including('Status: Experiment.')))
  end

  it 'reads the ids and fingerprints from the presenter reader of the same name' do
    values = {
      signing_key_id: 'key-a', signing_key_fingerprint: 'A' * 40,
      secondary_signing_key_id: 'key-b', secondary_signing_key_fingerprint: 'B' * 40
    }
    presenter = instance_double(ArtifactRegistry::RpmSettingsPresenter, values)
    ctx = { skip_type_authorization: [:read_artifact_central] }

    expect(values.keys.map { |key| resolve_field(key, presenter, ctx: ctx) }).to eq(values.values)
  end
end
