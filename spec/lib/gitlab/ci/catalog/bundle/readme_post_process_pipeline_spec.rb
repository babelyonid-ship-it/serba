# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Catalog::Bundle::ReadmePostProcessPipeline, feature_category: :pipeline_composition do
  describe '.filters' do
    subject(:filters) { described_class.filters }

    it 'rewrites readme links before UploadLinkFilter' do
      expect(filters.index(Gitlab::Ci::Catalog::Bundle::ReadmeLinkFilter))
        .to be < filters.index(::Banzai::Filter::UploadLinkFilter)
    end

    it { is_expected.to be_frozen }
  end
end
