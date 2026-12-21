# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Types::WorkItems::Widgets::EscalationStatusInputType, feature_category: :incident_management do
  it { expect(described_class.graphql_name).to eq('WorkItemWidgetEscalationStatusInput') }

  it { expect(described_class.arguments.keys).to contain_exactly('escalationStatus') }
end
