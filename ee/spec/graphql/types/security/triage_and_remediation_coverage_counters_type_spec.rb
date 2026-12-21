# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['TriageAndRemediationCoverageCounters'], feature_category: :security_asset_inventories do
  describe '.authorization_scopes' do
    it 'includes :ai_workflows' do
      expect(described_class.authorization_scopes).to include(:ai_workflows)
    end
  end

  describe 'field scopes' do
    it 'includes :ai_workflows scope for every field' do
      described_class.fields.each_value do |field|
        expect(field.scopes).to include(:api, :read_api, :ai_workflows), "#{field.name} lacks :ai_workflows"
      end
    end
  end
end
