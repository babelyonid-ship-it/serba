# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralManifestSelection'], feature_category: :artifact_registry do
  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralManifestSelection') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it { is_expected.to have_graphql_fields(:nodes, :has_more) }

  it 'lists non-null manifests and a non-null hasMore, experiment since 19.7', :aggregate_failures do
    expect(described_class.fields['nodes'].type.to_type_signature).to eq('[ArtifactCentralManifest!]!')
    expect(described_class.fields['hasMore'].type.to_type_signature).to eq('Boolean!')
    expect(described_class.fields.values)
      .to all(have_attributes(deprecation_reason: a_string_including('Status: Experiment.', 'GitLab 19.7')))
  end
end
