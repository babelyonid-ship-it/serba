# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelBoundary, feature_category: :ai_abstraction_layer do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:subgroup) { create(:group, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, group: subgroup, organization: organization) }

  let(:lists) do
    { excluded_developer_countries: [], blocked_families: [], blocked_providers: [], blocked_models: [] }
  end

  describe 'associations' do
    it { is_expected.to belong_to(:namespace).optional }
    it { is_expected.to belong_to(:project).optional }
  end

  describe '.for_level' do
    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: organization))
    end

    it 'returns an unsaved, empty boundary for a level without a row and does not create one' do
      boundary = nil

      expect { boundary = described_class.for_level(group) }.not_to change { described_class.count }

      expect(boundary).to be_new_record
      expect(boundary).to have_attributes(
        namespace_id: group.id, policy_version: 0, excluded_developer_countries: [], blocked_families: [],
        blocked_providers: [], blocked_models: [])
    end

    it 'finds the row of each level separately' do
      group_row = create(:ai_model_boundary, namespace: group, blocked_families: ['Claude'])
      subgroup_row = create(:ai_model_boundary, namespace: subgroup, blocked_providers: ['Bedrock'])
      project_row = create(:ai_model_boundary, project: project, blocked_models: [{ 'base_model' => 'gpt_6_astra',
                                                                                    'reason' => 'no_zdr' }])
      instance_row = create(:ai_model_instance_boundary, organization: organization,
        excluded_developer_countries: ['CN'])

      expect(described_class.for_level(group)).to eq(group_row)
      expect(described_class.for_level(subgroup)).to eq(subgroup_row)
      expect(described_class.for_level(project)).to eq(project_row)
      expect(described_class.for_level(:instance)).to eq(instance_row)
    end

    it 'raises for anything that is not a level' do
      expect { described_class.for_level('acme') }.to raise_error(ArgumentError)
    end
  end

  describe '.build_for_level' do
    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: organization))
    end

    it 'builds an unsaved boundary of the level without reading the rows that exist' do
      create(:ai_model_boundary, project: project, blocked_families: ['Claude'])
      create(:ai_model_instance_boundary, organization: organization, blocked_families: ['Claude'])

      expect(described_class.build_for_level(project))
        .to be_new_record.and have_attributes(project_id: project.id, blocked_families: [])
      expect(described_class.build_for_level(:instance))
        .to be_new_record.and have_attributes(organization_id: organization.id, blocked_families: [])
    end
  end

  describe '.for_levels' do
    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: organization))
    end

    let_it_be(:other_group) { create(:group, organization: organization) }

    it 'returns the rows of the groups, the project and the instance asked for, and no others' do
      wanted = [
        create(:ai_model_boundary, namespace: group), create(:ai_model_boundary, namespace: subgroup),
        create(:ai_model_boundary, project: project), create(:ai_model_instance_boundary, organization: organization)
      ]
      create(:ai_model_boundary, namespace: other_group)

      rows = described_class.for_levels(namespace_ids: [group.id, subgroup.id], project_id: project.id, instance: true)

      expect(rows).to match_array(wanted)
    end

    it 'leaves the project and the instance out when they are not asked for' do
      row = create(:ai_model_boundary, namespace: group)
      create(:ai_model_boundary, project: project)
      create(:ai_model_instance_boundary, organization: organization)

      expect(described_class.for_levels(namespace_ids: [group.id], project_id: nil, instance: false)).to eq([row])
    end

    it 'leaves out an instance without a row' do
      row = create(:ai_model_boundary, namespace: group)

      expect(described_class.for_levels(namespace_ids: [group.id], project_id: nil, instance: true)).to eq([row])
    end
  end

  describe '.delete_for_tenant' do
    let!(:group_row) { create(:ai_model_boundary, namespace: group) }
    let!(:subgroup_row) { create(:ai_model_boundary, namespace: subgroup) }
    let!(:project_row) { create(:ai_model_boundary, project: project) }

    it 'deletes the row of a group and no other' do
      described_class.delete_for_tenant(group: group)

      expect(described_class.all).to contain_exactly(subgroup_row, project_row)
    end

    it 'deletes the row of a project and no other' do
      described_class.delete_for_tenant(project: project)

      expect(described_class.all).to contain_exactly(group_row, subgroup_row)
    end

    it 'does nothing for a group without a row' do
      expect { described_class.delete_for_tenant(group: create(:group)) }.not_to change { described_class.count }
    end

    it 'requires exactly one tenant' do
      expect { described_class.delete_for_tenant }.to raise_error(ArgumentError)
      expect { described_class.delete_for_tenant(group: group, project: project) }.to raise_error(ArgumentError)
    end
  end

  describe '#set_by' do
    it 'is the full path of the group or project' do
      expect(build(:ai_model_boundary, namespace: subgroup).set_by).to eq(subgroup.full_path)
      expect(build(:ai_model_boundary, project: project).set_by).to eq(project.full_path)
    end
  end

  describe '#instance_level?' do
    it 'is false for a group or project boundary' do
      expect(build(:ai_model_boundary, namespace: group).instance_level?).to be(false)
      expect(build(:ai_model_boundary, project: project).instance_level?).to be(false)
    end
  end

  describe 'validations' do
    subject(:boundary) { build(:ai_model_boundary, namespace: group) }

    it { is_expected.to be_valid }

    it 'does not belong to a group and a project at once' do
      boundary.project = project

      expect(boundary).not_to be_valid
    end

    it 'belongs to a group or a project' do
      expect(build(:ai_model_boundary, namespace: nil)).not_to be_valid
    end

    describe 'the sharding key check constraint' do
      let(:row) { create(:ai_model_boundary, namespace: group) }

      it 'refuses a row with two owners' do
        expect { row.update_column(:project_id, project.id) }
          .to raise_error(ActiveRecord::StatementInvalid, /check_ai_model_boundaries_sharding_key/)
      end

      it 'refuses a row with no owner' do
        expect { row.update_column(:namespace_id, nil) }
          .to raise_error(ActiveRecord::StatementInvalid, /check_ai_model_boundaries_sharding_key/)
      end
    end

    it 'allows one row per group and project' do
      create(:ai_model_boundary, namespace: group)
      create(:ai_model_boundary, project: project)

      expect(build(:ai_model_boundary, namespace: group)).not_to be_valid
      expect(build(:ai_model_boundary, project: project)).not_to be_valid
    end

    it 'upcases and de-duplicates developer countries' do
      boundary.excluded_developer_countries = %w[cn CN us]

      expect(boundary).to be_valid
      expect(boundary.excluded_developer_countries).to eq(%w[CN US])
    end

    it 'rejects developer countries that are not two-letter codes' do
      boundary.excluded_developer_countries = %w[CN CHN 1A]

      expect(boundary).not_to be_valid
      expect(boundary.errors[:base]).to include(
        format(s_('ModelBoundary|Excluded developer countries must be two-letter country codes: %{codes}'),
          codes: 'CHN, 1A'))
    end

    it 'de-duplicates families, providers and models, and strips each blocked model' do
      boundary.blocked_families = %w[Claude Claude]
      boundary.blocked_providers = %w[Bedrock Bedrock]
      boundary.blocked_models = [{ 'base_model' => 'gpt_6_astra', 'reason' => 'cost' },
        { 'base_model' => 'gpt_6_astra', 'reason' => 'other' },
        { 'base_model' => ' gpt_5', 'reason' => 'cost' }, { 'base_model' => 'gpt_5 ', 'reason' => 'other' }]
      boundary.save!

      expect(boundary.reload.blocked_families).to eq(%w[Claude])
      expect(boundary.blocked_providers).to eq(%w[Bedrock])
      expect(boundary.blocked_models).to eq([{ 'base_model' => 'gpt_6_astra', 'reason' => 'cost' },
        { 'base_model' => 'gpt_5', 'reason' => 'cost' }])
    end

    it 'rejects blank families and providers' do
      boundary.blocked_families = ['Claude', ' ']

      expect(boundary).not_to be_valid
    end

    it 'rejects a family or provider longer than 255 characters, and keeps one of exactly 255' do
      boundary.blocked_providers = ['a' * 255]
      expect(boundary).to be_valid

      boundary.blocked_families = ['a' * 256]
      expect(boundary).not_to be_valid
      expect(boundary.errors[:base]).to include(
        format(s_('ModelBoundary|Blocked families and providers must be %{max} characters or fewer'), max: 255))
    end

    it 'rejects a model reason outside cost, no_zdr and other' do
      boundary.blocked_models = [{ 'base_model' => 'gpt_6_astra', 'reason' => 'dislike' }]

      expect(boundary).not_to be_valid
    end

    it 'rejects a blank base model' do
      boundary.blocked_models = [{ 'base_model' => '', 'reason' => 'cost' }]

      expect(boundary).not_to be_valid
    end

    it 'rejects a base model longer than 255 characters' do
      boundary.blocked_models = [{ 'base_model' => 'a' * 256, 'reason' => 'cost' }]

      expect(boundary).not_to be_valid
    end

    it 'rejects a blocked model that is not an object with the schema error, not an exception' do
      boundary.blocked_models = ['gpt_5']

      expect(boundary).not_to be_valid
      expect(boundary.errors[:blocked_models]).to include(_('must be a valid json schema'))
    end

    describe 'the size of blocked models' do
      let(:near_limit) do
        Array.new(described_class::MAX_LIST_ENTRIES) do |i|
          { 'base_model' => ("\u{1F600}" * 154) + format('%03d', i), 'reason' => 'cost' }
        end
      end

      def jsonb_text_bytesize(list)
        described_class.connection.select_value(
          described_class.sanitize_sql_array(['SELECT octet_length(?::jsonb::text)', Gitlab::Json.dump(list)]))
      end

      it 'is a list whose compact JSON fits and whose jsonb text does not' do
        expect(Gitlab::Json.dump(near_limit).bytesize).to be <= 64.kilobytes
        expect(jsonb_text_bytesize(near_limit)).to be > 64.kilobytes
      end

      it 'rejects such a list instead of failing the check constraint' do
        boundary.blocked_models = near_limit

        expect(boundary).not_to be_valid
        expect(boundary.errors[:blocked_models].join).to include('too large')
      end

      it 'saves a list whose jsonb text fits' do
        boundary.blocked_models = near_limit.first(90)

        expect(boundary.save).to be(true)
      end

      it 'reports the size once when the compact JSON is over the limit too' do
        boundary.blocked_models = Array.new(described_class::MAX_LIST_ENTRIES) do |i|
          { 'base_model' => ("\u{1F600}" * 252) + format('%03d', i), 'reason' => 'cost' }
        end

        expect(boundary).not_to be_valid
        expect(boundary.errors[:blocked_models].grep(/too large/).size).to eq(1)
      end
    end

    it 'caps every list' do
      boundary.blocked_families = Array.new(described_class::MAX_LIST_ENTRIES + 1) { |i| "family-#{i}" }

      expect(boundary).not_to be_valid
      expect(boundary.errors[:blocked_families]).to include(
        format(_('is too long (maximum is %{count} entries)'), count: described_class::MAX_LIST_ENTRIES))
    end

    it 'does not check names against the catalog' do
      boundary.blocked_families = ['Not In The Catalog']
      boundary.blocked_providers = ['Nowhere']
      boundary.blocked_models = [{ 'base_model' => 'not_a_model', 'reason' => 'other' }]

      expect(boundary).to be_valid
    end
  end

  describe '#replace_lists' do
    subject(:boundary) { described_class.for_level(group) }

    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: organization))
    end

    it 'stores every list and reports the first save as version 1' do
      boundary.replace_lists(
        excluded_developer_countries: ['CN'], blocked_families: ['Claude'], blocked_providers: ['Bedrock'],
        blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }])

      expect(boundary.reload).to have_attributes(
        policy_version: 1, excluded_developer_countries: ['CN'], blocked_families: ['Claude'],
        blocked_providers: ['Bedrock'], blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }])
    end

    it 'goes up by one on every save, including a save that changes nothing' do
      versions = Array.new(3) do
        boundary.replace_lists(**lists, blocked_families: ['Claude'])
        boundary.reload.policy_version
      end

      expect(versions).to eq([1, 2, 3])
    end

    it 'replaces the lists rather than adding to them' do
      boundary.replace_lists(**lists, blocked_families: ['Claude'])
      boundary.replace_lists(**lists, blocked_providers: ['Bedrock'])

      expect(boundary.reload).to have_attributes(blocked_families: [], blocked_providers: ['Bedrock'])
    end

    it 'saves an empty boundary' do
      expect(boundary.replace_lists(**lists)).to be(true)
      expect(boundary.reload.policy_version).to eq(1)
    end

    it 'leaves the stored version and lists alone when validation fails' do
      boundary.replace_lists(**lists, blocked_families: ['Claude'])

      expect(boundary.replace_lists(**lists, excluded_developer_countries: ['CHN'])).to be(false)
      expect(boundary.reload).to have_attributes(policy_version: 1, blocked_families: ['Claude'],
        excluded_developer_countries: [])
    end
  end
end
