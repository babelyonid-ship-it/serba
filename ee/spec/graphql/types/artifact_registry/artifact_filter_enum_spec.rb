# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ArtifactCentralArtifactFilter'], feature_category: :artifact_registry do
  specify { expect(described_class.graphql_name).to eq('ArtifactCentralArtifactFilter') }

  it 'offers one value per filter of the allow table, and no others' do
    expect(described_class.values.transform_values(&:value)).to eq(
      'NAME' => :search,
      'PUBLISHED' => :published,
      'LAST_DOWNLOADED' => :last_downloaded,
      'SIZE' => :size
    )
    expect(described_class.values.values.map(&:value))
      .to match_array(ArtifactRegistry::Formats::ARTIFACT_FILTER_KEYWORDS.keys)
  end
end
