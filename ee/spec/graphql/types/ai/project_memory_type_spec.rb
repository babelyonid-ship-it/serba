# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['AiProjectMemory'], feature_category: :duo_agent_platform do
  it { expect(described_class).to have_graphql_fields(:id, :summary, :content, :created_at) }

  it { expect(described_class).to require_graphql_authorizations(:read_ai_project_memory) }

  describe '.authorization_scopes' do
    it 'includes :ai_workflows' do
      expect(described_class.authorization_scopes).to include(:ai_workflows)
    end
  end

  describe 'field scopes' do
    %w[id summary content createdAt].each do |field_name|
      it "accepts the api, read_api, and ai_workflows scopes for the #{field_name} field" do
        expect(described_class.fields[field_name]).to have_graphql_scopes(:api, :read_api, :ai_workflows)
      end
    end
  end
end
