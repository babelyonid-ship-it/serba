# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['TimelineEventTagType'] do
  specify { expect(described_class.graphql_name).to eq('TimelineEventTagType') }

  specify { expect(described_class).to require_graphql_authorizations(:read_timeline_event_tag) }

  it 'exposes the expected fields' do
    expected_fields = %i[
      id
      name
    ]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  describe '.authorization_scopes' do
    it 'includes :ai_workflows' do
      expect(described_class.authorization_scopes).to include(:ai_workflows)
    end
  end

  describe 'fields with :ai_workflows scope' do
    %w[id name].each do |field_name|
      it "includes :ai_workflows scope for the #{field_name} field" do
        expect(described_class.fields[field_name].scopes).to include(:ai_workflows)
      end
    end
  end
end
