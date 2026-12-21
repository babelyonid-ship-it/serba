# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Ai::DapFactory::SoftwareFactoryStagesResolver, feature_category: :dap_triggers do
  describe '.authorization_scopes' do
    it 'adds ai_workflows to the scopes inherited from BaseResolver', :aggregate_failures do
      expect(described_class.authorization_scopes).to match_array([:api, :read_api, :ai_workflows])
      expect(described_class.authorization.permitted_scopes).to match_array([:api, :read_api, :ai_workflows])
    end
  end
end
