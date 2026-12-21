# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::WorkItems::SaveWorkItemSavedViewService, feature_category: :mcp_server do
  let(:service) { described_class.new(name: 'save_work_item_saved_view') }

  describe '#input_schema' do
    it 'adds the EE filters that list_work_items offers' do
      filters = service.input_schema.dig(:properties, :filters, :properties)

      expect(filters).to include(
        health_status_filter: { type: 'string', enum: %w[onTrack needsAttention atRisk] },
        status: {
          type: 'object',
          properties: { name: { type: 'string', description: 'Status name, for example "In progress".' } },
          required: %w[name],
          additionalProperties: false
        }
      )
    end
  end
end
