# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralImage'], :aggregate_failures, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralImage') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes the identifier, the name, the pull timestamp, the manifests connection, its count and selection' do
    is_expected.to have_graphql_fields(
      :id, :name, :last_downloaded_at, :manifests, :matching_manifests_count, :manifest_selection
    )
  end

  it 'charges the manifest selection for the rows it can return' do
    expect(described_class.fields['manifestSelection'].complexity.call(nil, {}, 7)).to eq(78)
  end

  describe 'field types' do
    where(:field_name, :type_name, :non_null) do
      'id'               | 'ID'     | true
      'name'             | 'String' | true
      'lastDownloadedAt' | 'Time'   | false
    end

    with_them do
      it 'renders the field as the declared type and nullability' do
        field = described_class.fields[field_name]

        expect(field.type.unwrap.graphql_name).to eq(type_name)
        expect(field.type.non_null?).to be(non_null)
      end
    end
  end

  describe 'the matching manifests count' do
    let(:field) { described_class.fields['matchingManifestsCount'] }

    it 'is a nullable list count taking the manifests filters, includeReferrers and includeChildren',
      :aggregate_failures do
      expect(field.type.unwrap.graphql_name).to eq('ArtifactCentralListCount')
      expect(field.type).to be_nullable
      expect(field.arguments.keys)
        .to contain_exactly('createdAfter', 'createdBefore', 'includeReferrers', 'includeChildren')
      expect(field.arguments['includeReferrers'].default_value).to be(false)
      expect(field.arguments['includeChildren'].default_value).to be(true)
      expect(field.arguments['includeChildren'].replace_null_with_default?).to be(true)
      expect(field.resolver).to eq(::Resolvers::ArtifactRegistry::MatchingManifestsCountResolver)
    end
  end

  it 'marks every field experiment ahead of general availability' do
    expect(described_class.fields.values)
      .to all(have_attributes(deprecation_reason: a_string_including('Status: Experiment.')))
  end
end
