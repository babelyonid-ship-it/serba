# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Security::AnalyzerStatusEnum, feature_category: :security_asset_inventories do
  specify { expect(described_class.graphql_name).to eq('AnalyzerStatusEnum') }

  it 'matches the analyzer_statuses values on the model' do
    expect(described_class.values.values.map(&:value)).to match_array(
      Security::AnalyzerProjectStatus.statuses.keys
    )
  end
end
