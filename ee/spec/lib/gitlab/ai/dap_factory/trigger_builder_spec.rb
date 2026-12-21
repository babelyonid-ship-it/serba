# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ai::DapFactory::TriggerBuilder, :aggregate_failures, feature_category: :dap_triggers do
  let(:definition) { Gitlab::Ai::DapFactory::Definition.current }
  let(:issue_type_id) { 1 }
  let(:work_item) { Ai::FlowTrigger::EVENT_TYPES[:work_item] }
  let(:merge_request) { Ai::FlowTrigger::EVENT_TYPES[:merge_request] }
  let(:code_conflict) { Ai::FlowTrigger::EVENT_TYPES[:merge_request_code_conflict] }

  let(:statuses) do
    {
      'triage' => 'Start', 'plan' => 'Planning breakdown', 'build' => 'In dev', 'verify' => 'Verifying',
      'review' => 'In review', 'ship' => 'Ready to ship', 'plan_approved' => 'Ready for development'
    }
  end

  let(:stages) do
    {
      'triage' => { 'enabled' => true },
      'plan' => { 'enabled' => true },
      'build' => { 'enabled' => true, 'mark_merge_requests_ready' => true },
      'review' => { 'enabled' => true, 'max_fix_runs' => 3 }
    }
  end

  let(:file) { { 'schema' => 2, 'name' => 'My factory', 'status' => statuses, 'stages' => stages } }

  let(:configuration) do
    result = Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.parse(file.to_yaml)

    result.configuration || raise("Invalid configuration: #{result.errors.map(&:message)}")
  end

  let(:entry_work_item_type_ids) { [issue_type_id] }

  let(:triggers) do
    described_class.new(definition: definition, configuration: configuration,
      entry_work_item_type_ids: entry_work_item_type_ids).build.index_by(&:factory_key)
  end

  # Today's Sync and dev-bureau's plan.mjs at 8db193b. Deliberate differences: match: all, the type rule on triage and
  # plan, pipeline_failed, one Build Status, dev-bureau's renamed keys with unchanged descriptions, and the
  # software_factory_enabled rule on triage and plan, which Sync has (work item 643280) and plan.mjs lacks.
  let(:todays_triggers) do
    scope = [rule('created_by_flow', true), rule('draft', false)]

    {
      'triage' => {
        description: 'Software Factory: triage', event_types: [work_item], flow: 'triage',
        filter: status_changed('Start', rule('work_item_type_id', issue_type_id),
          rule('software_factory_enabled', true)),
        status_on_finish: nil, ready_merge_requests_on_finish: false
      },
      'approved_plan' => {
        description: 'Software Factory: approved plan', event_types: [work_item], flow: 'triage',
        filter: status_changed('Ready for development', rule('work_item_type_id', issue_type_id),
          rule('software_factory_enabled', true)),
        status_on_finish: nil, ready_merge_requests_on_finish: false
      },
      'plan' => {
        description: 'Software Factory: plan', event_types: [work_item], flow: 'generate_workplan',
        filter: status_changed('Planning breakdown', rule('work_item_type_id', issue_type_id),
          rule('software_factory_enabled', true)),
        status_on_finish: 'Start', ready_merge_requests_on_finish: false
      },
      'build' => {
        description: 'Software Factory: build', event_types: [work_item], flow: 'developer',
        filter: status_changed('In dev', rule('software_factory_enabled', true)),
        status_on_finish: 'In review', ready_merge_requests_on_finish: true
      },
      'review_loop' => {
        description: 'Software Factory: review loop', event_types: [merge_request], flow: 'developer',
        filter: filter('merge_request', rule('action', 'requested_changes', 'pipeline_failed'), *scope),
        status_on_finish: nil, ready_merge_requests_on_finish: false
      },
      'merge_conflict' => {
        description: 'Software Factory: merge conflict', event_types: [code_conflict], flow: 'developer',
        filter: filter('merge_request_code_conflict', *scope),
        status_on_finish: nil, ready_merge_requests_on_finish: false
      },
      'relay' => {
        description: 'Software Factory: relay', event_types: [merge_request], flow: 'relay',
        filter: filter('merge_request', rule('action', 'merged'), *scope, rule('closes_blocking_work_item', true)),
        status_on_finish: nil, ready_merge_requests_on_finish: false
      }
    }
  end

  def rule(field, *values)
    { 'field' => field, 'operator' => 'in', 'value' => values }
  end

  def filter(event, *rules)
    { event => { 'match' => 'all', 'rules' => rules } }
  end

  def status_changed(status, *rules)
    filter('work_item', rule('action', 'status_changed'), rule('status.name', status), *rules)
  end

  it 'builds exactly the triggers that run today, for a full schema 2 file' do
    expect(triggers.keys).to match_array(todays_triggers.keys)

    todays_triggers.each do |key, today|
      built = triggers[key].to_h.except(:factory_key, :factory_stage).merge(flow: triggers[key].flow.key)

      expect(built).to eq(today), "#{key} differs from today: #{built.inspect}"
    end
  end

  it 'records the Stage of each trigger, and the Stage relay needs, so the feature flag turns every one off' do
    expect(triggers.transform_values(&:factory_stage)).to eq(
      'triage' => 'triage', 'approved_plan' => 'triage', 'plan' => 'plan', 'build' => 'build',
      'review_loop' => 'review', 'merge_conflict' => 'review', 'relay' => 'build'
    )
  end

  it 'runs the flow that the project chose for a Stage' do
    stages['build']['flow'] = 42
    stages['review']['flow'] = 'developer/v1'

    expect(triggers['build'].flow).to eq(42)
    expect(triggers['review_loop'].flow).to eq('developer/v1')
    expect(triggers['merge_conflict'].flow).to eq('developer/v1')
  end

  it 'creates the approved plan trigger only when the project sets status.plan_approved' do
    statuses.delete('plan_approved')

    expect(triggers.keys).not_to include('approved_plan')
    expect(triggers.keys).to include('triage')
  end

  it 'creates no trigger of a disabled Stage' do
    stages['plan'] = { 'enabled' => false }
    stages['triage'] = { 'enabled' => false }
    stages['review'] = { 'enabled' => false }
    stages['build'] = { 'enabled' => true, 'checkpoint' => true }

    expect(triggers.keys).to contain_exactly('build', 'relay')
  end

  it 'creates no trigger of a manual Stage' do
    stages['plan'] = { 'enabled' => false }
    stages['triage'] = { 'enabled' => true, 'manual' => true }
    stages['review'] = { 'enabled' => true, 'manual' => true }

    expect(triggers.keys).to contain_exactly('build', 'relay')
  end

  it 'creates relay when Build is enabled, even when Build is manual' do
    stages['build'] = { 'enabled' => true, 'manual' => true }

    expect(triggers.keys).to include('relay')
    expect(triggers.keys).not_to include('build')
  end

  it 'creates no relay when Build is not enabled' do
    stages['build'] = { 'enabled' => false }

    expect(triggers.keys).not_to include('relay', 'build')
  end

  describe 'next' do
    where(:enabled_after_build, :next_status) do
      [
        [{ 'verify' => { 'enabled' => true, 'manual' => true }, 'review' => { 'enabled' => true } }, 'Verifying'],
        [{ 'verify' => { 'enabled' => true, 'manual' => true } }, 'Verifying'],
        [{ 'review' => { 'enabled' => true } }, 'In review'],
        [{ 'verify' => { 'enabled' => false }, 'review' => { 'enabled' => true } }, 'In review'],
        [{ 'review' => { 'enabled' => true, 'manual' => true } }, 'In review'],
        [{ 'ship' => { 'enabled' => true, 'manual' => true } }, 'Ready to ship'],
        [{ 'review' => { 'enabled' => false }, 'ship' => { 'enabled' => true, 'manual' => true } }, 'Ready to ship']
      ]
    end

    with_them do
      let(:stages) do
        { 'triage' => { 'enabled' => true }, 'plan' => { 'enabled' => true }, 'build' => { 'enabled' => true } }
          .merge(enabled_after_build)
      end

      it 'sends work to the next enabled Stage, skipping disabled ones' do
        expect(triggers['build'].status_on_finish).to eq(next_status)
      end
    end
  end

  it 'stops the work after the flow at a Checkpoint' do
    stages['build'] = { 'enabled' => true, 'checkpoint' => true }
    stages['plan'] = { 'enabled' => true, 'checkpoint' => true }

    expect(triggers['build']).to have_attributes(status_on_finish: nil, ready_merge_requests_on_finish: false)
    expect(triggers['plan']).to have_attributes(status_on_finish: nil)
  end

  it 'sets no Status when no enabled Stage comes after Build and Build has no Checkpoint' do
    stages['review'] = { 'enabled' => false }

    expect(triggers['build'].status_on_finish).to be_nil
  end

  it 'leaves merge requests as drafts unless the project marks them ready' do
    stages['build'] = { 'enabled' => true }

    expect(triggers['build'].ready_merge_requests_on_finish).to be(false)
  end

  context 'with several entry work item types' do
    let(:entry_work_item_type_ids) { [1, 8] }

    it 'splices every one into the rule' do
      expect(triggers['triage'].filter['work_item']['rules']).to include(rule('work_item_type_id', 1, 8))
    end
  end
end
