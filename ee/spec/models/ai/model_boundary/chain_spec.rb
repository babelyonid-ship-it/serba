# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelBoundary::Chain, :enable_admin_mode, feature_category: :ai_abstraction_layer do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:user) { create(:admin) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:subgroup) { create(:group, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, group: subgroup, organization: organization) }
  let_it_be(:sibling) { create(:project, group: group, organization: organization) }

  let(:empty_lists) do
    { excluded_developer_countries: [], blocked_families: [], blocked_providers: [], blocked_models: [] }
  end

  before do
    allow(Ai::Setting).to receive(:for_current_or_default_organization)
      .and_return(Ai::Setting.new(organization: organization))
  end

  def block(base_model, reason = 'cost')
    { 'base_model' => base_model, 'reason' => reason }
  end

  def opus_rule(chain, providers: %w[Anthropic Bedrock], developer_country: 'US')
    chain.blocking_rule(base_model: 'claude_opus_5', family: 'Claude', developer_country: developer_country,
      providers: providers)
  end

  def save(level, **lists)
    lists[:blocked_models] = lists.fetch(:blocked_models, []).map(&:symbolize_keys)

    Ai::ModelBoundary::UpdateService.new(level, user, **empty_lists, **lists).execute
  end

  describe 'the levels of the chain' do
    before do
      create(:ai_model_boundary, project: project, blocked_families: ['Project'])
      create(:ai_model_boundary, namespace: subgroup, blocked_families: ['Subgroup'])
      create(:ai_model_instance_boundary, organization: organization, blocked_families: ['Instance'])
      create(:ai_model_boundary, namespace: group, blocked_families: ['Root'])
      create(:ai_model_boundary, project: sibling, blocked_families: ['Sibling'])
    end

    it 'reads the namespace ids of a subgroup root first' do
      expect(subgroup.self_and_ancestor_ids(hierarchy_order: :desc)).to eq([group.id, subgroup.id])
    end

    context 'on a self-managed instance' do
      it 'runs instance, root group, subgroup, project, whatever order the rows were saved in' do
        expect(described_class.for(project).boundaries.map(&:set_by))
          .to eq(['instance', group.full_path, subgroup.full_path, project.full_path])
      end

      it 'stops at the level, so a block below it does not reach up' do
        expect(described_class.for(subgroup).boundaries.map(&:set_by))
          .to eq(['instance', group.full_path, subgroup.full_path])
        expect(described_class.for(group).boundaries.map(&:set_by)).to eq(['instance', group.full_path])
      end

      it 'is only the instance for the instance' do
        expect(described_class.for(:instance).boundaries.map(&:set_by)).to eq(['instance'])
      end
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'runs root group, subgroup, project and ignores the saved instance row' do
        expect(described_class.for(project).boundaries.map(&:set_by))
          .to eq([group.full_path, subgroup.full_path, project.full_path])
        expect(described_class.for(group).blocked_families.pluck(:family)).to eq(['Root'])
      end

      it 'gives the instance level no blocks' do
        expect(described_class.for(:instance)).to be_empty
      end
    end
  end

  describe 'the effective lists' do
    before do
      create(:ai_model_instance_boundary, organization: organization, excluded_developer_countries: ['CN'],
        blocked_models: [block('claude_opus_5')])
      create(:ai_model_boundary, namespace: subgroup, blocked_providers: ['Bedrock'], blocked_families: ['Kimi'])
      create(:ai_model_boundary, project: project, blocked_models: [block('gpt_6_astra', 'no_zdr')])
    end

    it 'unions the blocks of every level, each with the level that set it' do
      chain = described_class.for(project)

      expect(chain.excluded_developer_countries).to eq([{ country: 'CN', set_by: 'instance' }])
      expect(chain.blocked_families).to eq([{ family: 'Kimi', set_by: subgroup.full_path }])
      expect(chain.blocked_providers).to eq([{ provider: 'Bedrock', set_by: subgroup.full_path }])
      expect(chain.blocked_models).to eq([
        { base_model: 'claude_opus_5', reason: 'cost', set_by: 'instance' },
        { base_model: 'gpt_6_astra', reason: 'no_zdr', set_by: project.full_path }
      ])
    end

    it 'keeps the parent as the setter, with its reason, when a child blocks the same thing' do
      save(project, excluded_developer_countries: ['CN'], blocked_providers: ['Bedrock'],
        blocked_models: [block('claude_opus_5', 'other')])

      chain = described_class.for(project)

      expect(chain.excluded_developer_countries).to eq([{ country: 'CN', set_by: 'instance' }])
      expect(chain.blocked_providers).to eq([{ provider: 'Bedrock', set_by: subgroup.full_path }])
      expect(chain.blocked_models).to eq([{ base_model: 'claude_opus_5', reason: 'cost', set_by: 'instance' }])
      expect(opus_rule(chain)).to have_attributes(rule: 'boundary.model', set_by: 'instance')
    end
  end

  describe '#own_boundary' do
    it 'is the saved row of the level, not of a parent' do
      create(:ai_model_boundary, namespace: group, policy_version: 7)
      row = create(:ai_model_boundary, project: project, policy_version: 2)

      expect(described_class.for(project).own_boundary).to eq(row)
    end

    it 'is an unsaved, empty boundary of the level when the level has no row' do
      create(:ai_model_boundary, namespace: group, policy_version: 7, blocked_families: ['Claude'])

      own = described_class.for(subgroup).own_boundary

      expect(own).to be_new_record
      expect(own).to have_attributes(namespace_id: subgroup.id, policy_version: 0, blocked_families: [])
    end

    it 'comes from the rows the lists were read from, even when the level is saved after they were read' do
      chain = described_class.for(subgroup)
      chain.blocked_families

      save(subgroup, blocked_families: ['GPT'])

      expect(chain.own_boundary).to have_attributes(policy_version: 0, blocked_families: [])
    end

    it 'is the saved row it is given, with the lists of that row, even when the level is saved again' do
      saved = save(subgroup, blocked_families: ['GPT']).payload
      save(subgroup, blocked_families: ['Kimi'])

      chain = described_class.for(subgroup, saved: saved)

      expect(chain.own_boundary).to have_attributes(policy_version: 1, blocked_families: ['GPT'])
      expect(chain.blocked_families.pluck(:family)).to eq(['GPT'])
    end
  end

  describe '#empty?' do
    it 'is true without rows and with rows that hold no blocks' do
      expect(described_class.for(project)).to be_empty

      create(:ai_model_boundary, namespace: group)
      create(:ai_model_instance_boundary, organization: organization)

      expect(described_class.for(project)).to be_empty
    end

    it 'is false once any level of the chain holds a block' do
      create(:ai_model_instance_boundary, organization: organization, blocked_providers: ['Bedrock'])

      expect(described_class.for(project)).not_to be_empty
    end
  end

  describe '#blocking_rule' do
    it 'allows everything when no level blocks anything' do
      expect(opus_rule(described_class.for(project))).to be_nil
    end

    it 'reports the rules in the order family, model, provenance, provider, whichever level set them' do
      create(:ai_model_instance_boundary, organization: organization, blocked_providers: ['Anthropic'])
      create(:ai_model_boundary, namespace: group, excluded_developer_countries: ['US'])
      create(:ai_model_boundary, namespace: subgroup, blocked_models: [block('claude_opus_5')],
        blocked_providers: ['Bedrock'])
      project_row = create(:ai_model_boundary, project: project, blocked_families: ['Claude'])

      reported = []
      reported << opus_rule(described_class.for(project)).to_h
      project_row.update!(blocked_families: [])
      reported << opus_rule(described_class.for(project)).to_h
      Ai::ModelBoundary.for_level(subgroup).update!(blocked_models: [])
      reported << opus_rule(described_class.for(project)).to_h
      Ai::ModelBoundary.for_level(group).update!(excluded_developer_countries: [])
      reported << opus_rule(described_class.for(project)).to_h

      expect(reported).to eq([
        { rule: 'boundary.family', set_by: project.full_path },
        { rule: 'boundary.model', set_by: subgroup.full_path },
        { rule: 'boundary.provenance', set_by: group.full_path },
        { rule: 'boundary.provider', set_by: subgroup.full_path }
      ])
    end

    context 'with developer countries excluded at two levels' do
      before do
        create(:ai_model_instance_boundary, organization: organization, excluded_developer_countries: ['CN'])
        create(:ai_model_boundary, namespace: subgroup, excluded_developer_countries: ['RU'])
      end

      it 'blocks a model by the level that excluded its country' do
        chain = described_class.for(project)

        expect(opus_rule(chain, developer_country: 'RU')).to have_attributes(rule: 'boundary.provenance',
          set_by: subgroup.full_path)
        expect(opus_rule(chain, developer_country: 'CN')).to have_attributes(set_by: 'instance')
        expect(opus_rule(chain, developer_country: 'US')).to be_nil
      end

      it 'blocks a model with no recorded country by the top-most exclusion' do
        expect(opus_rule(described_class.for(project), developer_country: nil))
          .to have_attributes(rule: 'boundary.provenance', set_by: 'instance')
      end
    end

    it 'blocks a model with no recorded country once a parent excludes any country' do
      create(:ai_model_boundary, namespace: group, excluded_developer_countries: ['CN'])

      expect(opus_rule(described_class.for(project), developer_country: nil))
        .to have_attributes(rule: 'boundary.provenance', set_by: group.full_path)
    end

    it 'allows a model with no recorded country when no level excludes a country' do
      create(:ai_model_boundary, namespace: group, blocked_providers: ['Bedrock'])

      expect(opus_rule(described_class.for(project), developer_country: nil)).to be_nil
    end

    context 'with the providers of a model blocked at different levels' do
      before do
        create(:ai_model_boundary, namespace: group, blocked_providers: ['Anthropic'])
      end

      it 'allows the model while one level still leaves it a provider' do
        expect(opus_rule(described_class.for(subgroup))).to be_nil
      end

      it 'blocks the model once the chain blocks every provider, and reports the lowest of those blocks' do
        create(:ai_model_boundary, namespace: subgroup, blocked_providers: ['Bedrock'])

        expect(opus_rule(described_class.for(project)))
          .to have_attributes(rule: 'boundary.provider', set_by: subgroup.full_path)
      end

      it 'reports the lowest block whichever provider it is' do
        create(:ai_model_boundary, project: project, blocked_providers: ['Bedrock'])
        create(:ai_model_boundary, namespace: subgroup, blocked_providers: ['Anthropic'])

        expect(opus_rule(described_class.for(project))).to have_attributes(set_by: project.full_path)
      end

      it 'blocks a single variant served only by a blocked provider' do
        expect(opus_rule(described_class.for(project), providers: ['Anthropic']))
          .to have_attributes(rule: 'boundary.provider', set_by: group.full_path)
      end
    end
  end

  describe 'narrowing only' do
    before do
      save(group, excluded_developer_countries: ['CN'], blocked_models: [block('claude_opus_5')])
      save(subgroup, blocked_providers: ['Bedrock'])
    end

    it 'keeps every inherited block, with the parent as setter, after a child saves no blocks' do
      expect(save(subgroup)).to be_success
      expect(save(project)).to be_success

      chain = described_class.for(project)

      expect(chain.excluded_developer_countries).to eq([{ country: 'CN', set_by: group.full_path }])
      expect(chain.blocked_models).to eq([{ base_model: 'claude_opus_5', reason: 'cost', set_by: group.full_path }])
      expect(chain.blocked_providers).to be_empty
      expect(Ai::ModelBoundary.for_level(project).policy_version).to eq(1)
    end

    it 'keeps a model of an excluded country blocked when the project excludes no countries' do
      save(project, excluded_developer_countries: [])

      rule = described_class.for(project).blocking_rule(base_model: 'kimi_k3', family: 'Kimi',
        developer_country: 'CN', providers: ['Fireworks'])

      expect(rule).to have_attributes(rule: 'boundary.provenance', set_by: group.full_path)
    end

    it 'reports the parent as setter when a child saves a block the parent already holds' do
      save(project, excluded_developer_countries: ['CN'], blocked_providers: ['Bedrock'])

      chain = described_class.for(project)

      expect(chain.excluded_developer_countries).to eq([{ country: 'CN', set_by: group.full_path }])
      expect(chain.blocked_providers).to eq([{ provider: 'Bedrock', set_by: subgroup.full_path }])
    end
  end

  describe 'queries' do
    def deep_project(depth)
      parent = create(:group, organization: organization)
      (depth - 1).times { parent = create(:group, parent: parent, organization: organization) }
      create(:project, group: parent, organization: organization).tap do |leaf|
        leaf.namespace.self_and_ancestors.each do |level|
          create(:ai_model_boundary, namespace: level, blocked_families: ["Family #{level.id}"])
        end
        create(:ai_model_boundary, project: leaf, blocked_providers: ['Bedrock'])
      end
    end

    def queries_for(project)
      fresh = Project.find(project.id)

      ActiveRecord::QueryRecorder.new do
        chain = described_class.for(fresh)
        chain.blocked_families.each { |entry| entry[:set_by] }
        chain.own_boundary.policy_version
        opus_rule(chain)
      end.count
    end

    it 'loads a chain in the same number of queries whatever its depth' do
      create(:ai_model_instance_boundary, organization: organization, blocked_families: ['Instance'])
      shallow = deep_project(1)
      deep = deep_project(6)

      expect(described_class.for(deep).blocked_families.size).to eq(7)
      expect(queries_for(deep)).to eq(queries_for(shallow))
    end
  end
end
