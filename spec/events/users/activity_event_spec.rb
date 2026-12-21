# frozen_string_literal: true

require 'fast_spec_helper'
require_relative '../../../app/events/users/activity_event'
require_relative '../../support/shared_examples/events/event_with_schema_shared_examples'

RSpec.describe Users::ActivityEvent, feature_category: :seat_cost_management do
  it_behaves_like 'an event with schema',
    valid_data: { user_id: 1, namespace_id: 2, namespace_type: 'Group' },
    missing_required: %i[user_id namespace_id],
    invalid_types: { user_id: 'not_an_integer', namespace_id: 'not_an_integer', namespace_type: 1 }

  it 'accepts data without namespace_type' do
    expect { described_class.new(data: { user_id: 1, namespace_id: 2 }) }.not_to raise_error
  end

  describe '.build' do
    let(:user) { double(id: 1) }
    let(:root_namespace) { double(id: 2, type: 'User') }
    let(:resource_parent) { double(root_ancestor: root_namespace) }

    it 'builds the event for the root namespace of the resource parent' do
      event = described_class.build(user: user, resource_parent: resource_parent)

      expect(event.data).to eq('user_id' => 1, 'namespace_id' => 2, 'namespace_type' => 'User')
    end
  end
end
