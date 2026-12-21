# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::TypesFramework::SystemDefined::Definitions::TestCase, feature_category: :quality_management do
  describe '.widgets' do
    it 'returns the correct list of widgets' do
      expected_widgets = %w[
        agent_plan
        ai_session
        assignees
        award_emoji
        crm_contacts
        current_user_todos
        custom_fields
        decision_log
        description
        designs
        development
        email_participants
        error_tracking
        health_status
        hierarchy
        iteration
        labels
        linked_items
        linked_resources
        milestone
        notes
        notifications
        participants
        start_and_due_date
        status
        time_tracking
        vulnerabilities
        weight
      ]

      expect(described_class.widgets).to match_array(expected_widgets)
    end
  end

  describe '.widget_options' do
    it 'returns an empty hash' do
      expect(described_class.widget_options).to eq({})
    end
  end

  describe '.configuration' do
    it 'returns the correct configuration hash' do
      expected_configuration = {
        id: 3,
        name: 'Test Case',
        base_type: 'test_case',
        icon_name: "work-item-test-case"
      }

      expect(described_class.configuration).to eq(expected_configuration)
    end
  end

  describe '.license_name' do
    it 'returns :quality_management' do
      expect(described_class.license_name).to eq(:quality_management)
    end
  end

  describe 'boolean flags' do
    it 'returns the correct values', :aggregate_failures do
      expect(described_class.use_legacy_view?).to be(true)
      expect(described_class.creatable?).to be(false)
      expect(described_class.filterable_board_view?).to be(true)
      expect(described_class.disabled_workflow_type?).to be(true)
      expect(described_class.configurable?).to be(false)
      expect(described_class.supports_move_action?).to be(true)
    end
  end

  describe '.allowed_child_types' do
    it 'allows tasks as children' do
      expect(described_class.allowed_child_types).to eq([{ type: :task, maximum_depth: 1 }])
    end
  end

  describe '.licenses_for_parent' do
    it 'requires the epics license for an epic parent' do
      expect(described_class.licenses_for_parent).to eq({ 'epic' => :epics })
    end
  end
end
