# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::TokenExchange::AuthorizationDetails::AgentTranscripts, feature_category: :system_access do
  describe '.build' do
    let(:project) { build_stubbed(:project) }

    it 'names the project by its global ID' do
      expect(described_class.build(project, %w[read write])).to eq(
        type: 'gitlab_agent_transcripts', actions: %w[read write], project: "gid://gitlab/Project/#{project.id}"
      )
    end
  end
end
