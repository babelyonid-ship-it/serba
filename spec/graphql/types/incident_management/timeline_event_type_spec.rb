# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['TimelineEventType'] do
  specify { expect(described_class.graphql_name).to eq('TimelineEventType') }

  specify { expect(described_class).to require_graphql_authorizations(:read_timeline_event) }

  it 'exposes the expected fields' do
    expected_fields = %i[
      id
      author
      updated_by_user
      incident
      note
      note_html
      promoted_from_note
      editable
      action
      occurred_at
      created_at
      updated_at
      timeline_event_tags
    ]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  describe '.authorization_scopes' do
    it 'includes :ai_workflows' do
      expect(described_class.authorization_scopes).to include(:ai_workflows)
    end
  end

  describe 'fields with :ai_workflows scope' do
    %w[id author updatedByUser note promotedFromNote editable action occurredAt createdAt updatedAt
      noteHtml timelineEventTags incident].each do |field_name|
      it "includes :ai_workflows scope for the #{field_name} field" do
        expect(described_class.fields[field_name].scopes).to include(:ai_workflows)
      end
    end
  end
end
