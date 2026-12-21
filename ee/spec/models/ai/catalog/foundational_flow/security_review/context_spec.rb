# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::SecurityReview::Context, feature_category: :duo_agent_platform do
  let(:schema_path) do
    Rails.root.join('app/validators/json_schemas/agent_platform/agent_platform_security_review_context/1.0.0.json')
  end

  let(:schema) { JSONSchemer.schema(schema_path) }

  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: subgroup) }
  let_it_be(:other_project) { create(:project, group: create(:group)) }

  let(:variable) { 'SECURITY_REVIEW_HOLD_BACK_TIER_3' }
  let(:target) { project }

  subject(:fields) do
    described_class.call(
      runtime_context: Ai::DuoWorkflows::AdditionalContext::RuntimeContext.new(
        project: target, resource: nil, goal: nil, primary_branch: nil, user: nil
      )
    )
  end

  it 'is nil when no variable is set, so the flow runs with its defaults' do
    expect(fields).to be_nil
  end

  context 'without a project' do
    let(:target) { nil }

    it 'is nil' do
      expect(fields).to be_nil
    end
  end

  context 'when the project is in a personal namespace' do
    let(:target) { create(:project, namespace: create(:user, :with_namespace).namespace) }

    it 'is nil' do
      expect(fields).to be_nil
    end
  end

  context 'when the project sets the variable' do
    before do
      create(:ci_variable, project: project, key: variable, value: 'true')
    end

    it 'holds back Tier 3' do
      expect(fields).to eq('hold_back_tier_3' => 'true')
    end

    it 'is valid against the schema' do
      expect(schema.valid?(fields)).to be(true), schema.validate(fields).to_a.inspect
    end

    context 'with another project' do
      let(:target) { other_project }

      it 'is not affected' do
        expect(fields).to be_nil
      end
    end
  end

  describe 'schema' do
    it 'is rejected by the schema unless it is the string "true"', :aggregate_failures do
      [true, false, 'false', 'TRUE', ''].each do |value|
        expect(schema.valid?({ 'hold_back_tier_3' => value })).to be(false), "accepted #{value.inspect}"
      end
    end
  end

  context 'with a differently written true' do
    ['TRUE', ' true '].each do |value|
      it "holds back Tier 3 for #{value.inspect}" do
        create(:ci_variable, project: project, key: variable, value: value)

        expect(fields).to eq('hold_back_tier_3' => 'true')
      end
    end
  end

  context 'with a value that is not true' do
    %w[false 0 off nope yes 1 on].push('').each do |value|
      it "is nil for #{value.inspect}" do
        create(:ci_variable, project: project, key: variable, value: value)

        expect(fields).to be_nil
      end
    end
  end

  context 'when the variable is protected or has an environment scope' do
    it 'counts a protected variable' do
      create(:ci_variable, project: project, key: variable, value: 'true', protected: true)

      expect(fields).to eq('hold_back_tier_3' => 'true')
    end

    it 'ignores a variable with another environment scope' do
      create(:ci_variable, project: project, key: variable, value: 'true', environment_scope: 'production')

      expect(fields).to be_nil
    end

    it 'lets a protected project variable override a group variable' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')
      create(:ci_variable, project: project, key: variable, value: 'false', protected: true)

      expect(fields).to be_nil
    end

    it 'does not let a project variable with another environment scope override a group variable' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')
      create(:ci_variable, project: project, key: variable, value: 'false', environment_scope: 'production')

      expect(fields).to eq('hold_back_tier_3' => 'true')
    end
  end

  context 'when the variable is a file' do
    it 'ignores a project file variable' do
      create(:ci_variable, :file, project: project, key: variable, value: 'true')

      expect(fields).to be_nil
    end

    it 'ignores a group file variable' do
      create(:ci_group_variable, :file, group: group, key: variable, value: 'true')

      expect(fields).to be_nil
    end

    it 'falls through a file variable on the nearest group to an ancestor group' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')
      create(:ci_group_variable, :file, group: subgroup, key: variable, value: 'false')

      expect(fields).to eq('hold_back_tier_3' => 'true')
    end
  end

  context 'when a group variable is protected or has an environment scope' do
    it 'counts a protected group variable' do
      create(:ci_group_variable, group: group, key: variable, value: 'true', protected: true)

      expect(fields).to eq('hold_back_tier_3' => 'true')
    end

    it 'ignores a group variable with another environment scope' do
      create(:ci_group_variable, group: group, key: variable, value: 'true', environment_scope: 'production')

      expect(fields).to be_nil
    end
  end

  context 'when a group sets the variable' do
    it 'applies to the projects of the group and of its subgroups' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')

      expect(fields).to eq('hold_back_tier_3' => 'true')
    end

    context 'with a project outside the group' do
      let(:target) { other_project }

      it 'does not apply' do
        create(:ci_group_variable, group: group, key: variable, value: 'true')

        expect(fields).to be_nil
      end
    end

    it 'lets the nearest group win' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')
      create(:ci_group_variable, group: subgroup, key: variable, value: 'false')

      expect(fields).to be_nil
    end

    it 'lets the project variable override the group variable' do
      create(:ci_group_variable, group: group, key: variable, value: 'true')
      create(:ci_variable, project: project, key: variable, value: 'false')

      expect(fields).to be_nil
    end
  end

  describe 'through the foundational flow context builder' do
    let(:flow) { Ai::Catalog::FoundationalFlow.security_review_v1 }

    subject(:envelopes) do
      Ai::DuoWorkflows::AdditionalContext::FoundationalFlowContextBuilder.new(flow: flow).build(
        runtime_context: Ai::DuoWorkflows::AdditionalContext::RuntimeContext.new(
          project: target, resource: nil, goal: nil, primary_branch: nil, user: nil
        )
      )
    end

    it 'sends no envelope when the setting is off' do
      expect(envelopes).to eq([])
    end

    it 'sends the envelope under the category of the flow when the setting is on' do
      create(:ci_variable, project: project, key: variable, value: 'true')

      expect(envelopes).to eq([
        Ai::DuoWorkflows::AdditionalContext::Envelope.wrap(
          category: 'agent_platform_security_review_context', fields: { 'hold_back_tier_3' => 'true' }
        )
      ])
    end
  end
end
