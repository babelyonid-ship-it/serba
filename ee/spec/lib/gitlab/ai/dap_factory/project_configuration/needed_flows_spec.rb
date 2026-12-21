# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ai::DapFactory::ProjectConfiguration::NeededFlows, :aggregate_failures, feature_category: :dap_triggers do
  let(:configuration_class) { Gitlab::Ai::DapFactory::ProjectConfiguration }
  let(:data) { YAML.safe_load_file(File.join(Gitlab::Ai::DapFactory::Definition::DIRECTORY, 'v1.yml')) }
  let(:definition) { Gitlab::Ai::DapFactory::Definition.new(data) }
  let(:stages) { { 'plan' => {}, 'build' => {}, 'review' => {} } }
  let(:plan_approved_status) { nil }
  let(:configuration) { build_configuration(stages, plan_approved_status) }

  subject(:needed_flows) { described_class.new(configuration, definition).to_a }

  def build_configuration(enabled, plan_approved_status)
    stages = configuration_class::STAGES.map do |key|
      next configuration_class::Stage.disabled(key) unless enabled.key?(key)

      options = enabled[key]
      configuration_class::Stage.new(key: key, enabled: true, manual: options.fetch(:manual, false),
        checkpoint: false, flow: options[:flow], mark_merge_requests_ready: false, metadata: nil, status: key)
    end

    configuration_class.new(schema: 2, name: 'Factory', stages: stages, plan_approved_status: plan_approved_status,
      review: nil)
  end

  def needed(flow, stage, kind = :default)
    have_attributes(flow: flow, stage: stage, kind: kind)
  end

  it 'lists the default flow of each Stage that runs one, and the fixed trigger flows, once for each Stage' do
    expect(needed_flows).to contain_exactly(
      needed(definition.flow('generate_workplan'), 'plan'),
      needed(definition.flow('developer'), 'build'),
      needed(definition.flow('developer'), 'review'),
      needed(definition.flow('relay'), 'build', :fixed))
  end

  it 'points a default flow at its Stage' do
    expect(needed_flows.map(&:path)).to contain_exactly('stages.plan', 'stages.build', 'stages.review',
      'stages.build')
  end

  context 'when Stages pick their own flow' do
    let(:stages) { { 'build' => { flow: 42 }, 'review' => { flow: 42 } } }

    it 'lists the flow for each Stage that picks it, before the other flows' do
      expect(needed_flows).to match([
        needed(42, 'build', :picked),
        needed(42, 'review', :picked),
        needed(definition.flow('relay'), 'build', :fixed)
      ])
      expect(needed_flows.first(2).map(&:path)).to eq(%w[stages.build.flow stages.review.flow])
    end
  end

  context 'when a Stage is manual' do
    let(:stages) { { 'build' => { flow: 'developer/v1' }, 'review' => { manual: true, flow: 42 } } }

    it 'skips its flow, but keeps the fixed trigger flows that only need the Stage enabled' do
      expect(needed_flows).to contain_exactly(
        needed('developer/v1', 'build', :picked),
        needed(definition.flow('relay'), 'build', :fixed))
    end
  end

  context 'when a trigger only runs with a status' do
    let(:data) { super().deep_merge('triggers' => { 'approved_plan' => { 'flow' => 'relay' } }) }
    let(:stages) { { 'triage' => {} } }

    it 'skips its flow while the status is not set' do
      expect(needed_flows).to contain_exactly(needed(definition.flow('triage'), 'triage'))
    end

    context 'when the status is set' do
      let(:plan_approved_status) { 'Approved' }

      it 'lists its flow' do
        expect(needed_flows).to contain_exactly(
          needed(definition.flow('triage'), 'triage'),
          needed(definition.flow('relay'), 'triage', :fixed))
      end
    end
  end

  describe 'the triggers TriggerBuilder builds' do
    let(:definition) { Gitlab::Ai::DapFactory::Definition.current }

    where(:stages) do
      [
        [Gitlab::Ai::DapFactory::ProjectConfiguration::STAGES.index_with { {} }],
        [{ 'triage' => { flow: 7 }, 'plan' => { flow: 'workplan/v1' }, 'build' => { flow: 42 },
           'review' => { flow: 42 } }],
        [{ 'build' => { manual: true }, 'review' => {} }]
      ]
    end

    with_them do
      let(:plan_approved_status) { 'Approved' }

      it 'run the same flows' do
        triggers = Gitlab::Ai::DapFactory::TriggerBuilder.new(definition: definition, configuration: configuration,
          entry_work_item_type_ids: [1]).build

        expect(needed_flows.map(&:flow).uniq).to match_array(triggers.map(&:flow).uniq)
      end
    end
  end
end
