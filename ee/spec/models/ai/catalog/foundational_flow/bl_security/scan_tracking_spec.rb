# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::ScanTracking, :saas, feature_category: :duo_agent_platform do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

  let(:restarted) { false }

  subject(:track) { described_class.call(workflow: workflow, restarted: restarted) }

  def create_variable(value)
    create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: value)
  end

  def expect_event_with_label(label)
    expect { track }.to trigger_internal_events('create_business_logic_security_scan')
      .with(user: user, project: project, namespace: project.namespace, category: 'InternalEventTracking',
        additional_properties: { label: label })
      .once
  end

  it 'defaults the label to low when BL_SCAN_EFFORT is unset' do
    expect_event_with_label('low')
  end

  %w[low standard high].each do |level|
    it "uses #{level} as the label when BL_SCAN_EFFORT is #{level}" do
      create_variable(level)

      expect_event_with_label(level)
    end
  end

  it 'normalizes the label' do
    create_variable(' High ')

    expect_event_with_label('high')
  end

  it 'uses low as the label when BL_SCAN_EFFORT is blank' do
    create_variable('')

    expect_event_with_label('low')
  end

  it 'uses low as the label when BL_SCAN_EFFORT is unknown' do
    create_variable('maximum')

    expect_event_with_label('low')
  end

  context 'when the session is a restart' do
    let(:restarted) { true }

    it 'does not trigger the event' do
      expect { track }.not_to trigger_internal_events('create_business_logic_security_scan')
    end
  end

  context 'when the session has no project' do
    let(:workflow) { build_stubbed(:duo_workflows_workflow, project: nil, user: user) }

    it 'does not trigger the event' do
      expect { track }.not_to trigger_internal_events('create_business_logic_security_scan')
    end
  end
end
