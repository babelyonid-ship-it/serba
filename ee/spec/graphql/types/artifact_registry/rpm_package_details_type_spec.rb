# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralRpmPackageDetails'], feature_category: :artifact_registry do
  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralRpmPackageDetails') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes every RPM list-element field, including the versions connection, plus the architectures' do
    is_expected.to have_graphql_fields(:id, :name, :versions_count, :last_downloaded_at, :versions, :architectures)
  end

  describe 'the architectures field' do
    it 'is a nullable list of non-null strings, absent from the list element', :aggregate_failures do
      expect(described_class.fields['architectures'].type.to_type_signature).to eq('[String!]')
      expect(GitlabSchema.types['ArtifactCentralRpmPackage'].fields).not_to have_key('architectures')
    end
  end

  it 'is a distinct schema type from the RPM list element, sharing no interface with it',
    :aggregate_failures do
    expect(described_class).not_to eq(GitlabSchema.types['ArtifactCentralRpmPackage'])
    expect(described_class.interfaces).to be_empty
  end
end
