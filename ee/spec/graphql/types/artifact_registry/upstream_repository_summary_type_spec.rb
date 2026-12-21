# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralUpstreamRepositorySummary'], feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  subject { described_class }

  specify { expect(described_class.graphql_name).to eq('ArtifactCentralUpstreamRepositorySummary') }

  it { is_expected.to require_graphql_authorizations(:read_artifact_central) }

  it 'exposes the identifier, name, format, kind, user permissions, visibility, size, and settings' do
    is_expected.to have_graphql_fields(:id, :name, :format, :kind, :user_permissions, :visibility, :size_bytes,
      :settings)
  end

  describe 'field types' do
    where(:field_name, :type_name, :non_null) do
      'id'              | 'ID'                                               | true
      'name'            | 'String'                                           | true
      'format'          | 'ArtifactCentralRepositoryFormat'                  | true
      'kind'            | 'ArtifactCentralUpstreamRepositoryKind'            | false
      'userPermissions' | 'ArtifactCentralRepositoryPermissions'             | true
      'visibility'      | 'ArtifactCentralRepositoryVisibility'              | false
      'sizeBytes'       | 'BigInt'                                           | false
      'settings'        | 'ArtifactCentralUpstreamRepositorySummarySettings' | false
    end

    with_them do
      it 'renders the field as the declared type and nullability', :aggregate_failures do
        field = described_class.fields[field_name]

        expect(field.type.unwrap.graphql_name).to eq(type_name)
        expect(field.type.non_null?).to be(non_null)
      end
    end
  end

  it 'marks every field experiment ahead of general availability' do
    expect(described_class.fields.values)
      .to all(have_attributes(deprecation_reason: a_string_including('Status: Experiment.')))
  end
end
