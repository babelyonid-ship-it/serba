# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralGoPackageDetails'], feature_category: :artifact_registry do
  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralGoPackageDetails') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes every Go list-element field, including the versions connection' do
    is_expected.to have_graphql_fields(:id, :path, :last_downloaded_at, :versions)
  end
end
