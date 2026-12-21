# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Analytics::KnowledgeGraph::EnabledNamespace, feature_category: :knowledge_graph do
  let_it_be(:namespace) { create(:group, :public) }

  subject { create(:knowledge_graph_enabled_namespace, namespace: namespace) }

  describe 'relations' do
    it { is_expected.to belong_to(:namespace).inverse_of(:knowledge_graph_enabled_namespace) }
  end

  describe 'validations' do
    it 'only allows root namespaces to be indexed' do
      subgroup = create(:group, parent: namespace)
      enabled_namespace = described_class.new(namespace: subgroup)

      expect(enabled_namespace).to be_invalid
      expect(enabled_namespace.errors.full_messages).to include('Only top-level groups can be indexed.')
    end

    it 'allows root namespaces to be indexed' do
      root_namespace = create(:group)

      expect(described_class.new(namespace: root_namespace)).to be_valid
    end

    it 'does not allow excluded root namespaces to be indexed' do
      create(:knowledge_graph_excluded_namespace, namespace: namespace)
      enabled_namespace = described_class.new(namespace: namespace)

      expect(enabled_namespace).to be_invalid
      expect(enabled_namespace.errors[:base]).to include(
        'This top-level group is excluded. Remove the exclusion to turn on GitLab Orbit.'
      )
    end
  end

  describe 'scopes' do
    let_it_be(:enabled_namespace) { create(:knowledge_graph_enabled_namespace, namespace: namespace) }

    describe '.for_root_namespace_id' do
      let_it_be(:another_enabled_namespace) { create(:knowledge_graph_enabled_namespace) }

      it 'returns records for the specified namespace' do
        expect(described_class.for_root_namespace_id(namespace.id)).to contain_exactly(enabled_namespace)
      end
    end

    describe '.for_organization' do
      let_it_be(:other_org) { create(:organization) }
      let_it_be(:other_org_group) { create(:group, organization: other_org) }
      let_it_be(:other_org_enabled) { create(:knowledge_graph_enabled_namespace, namespace: other_org_group) }

      it 'returns only records whose namespace belongs to the organization' do
        expect(described_class.for_organization(namespace.organization_id)).to contain_exactly(enabled_namespace)
        expect(described_class.for_organization(other_org.id)).to contain_exactly(other_org_enabled)
      end
    end

    describe '.with_internal_or_public_visibility' do
      let_it_be(:private_group) { create(:group, :private) }
      let_it_be(:internal_group) { create(:group, :internal) }
      let_it_be(:private_enabled) { create(:knowledge_graph_enabled_namespace, namespace: private_group) }
      let_it_be(:internal_enabled) { create(:knowledge_graph_enabled_namespace, namespace: internal_group) }

      it 'returns records for internal and public namespaces and excludes private ones' do
        expect(described_class.with_internal_or_public_visibility)
          .to contain_exactly(enabled_namespace, internal_enabled)
      end
    end

    describe '.recent' do
      it 'returns ordered by id desc' do
        enabled_namespace_2 = create(:knowledge_graph_enabled_namespace)

        expect(described_class.recent).to match([enabled_namespace_2, enabled_namespace])
      end
    end

    describe '.with_limit' do
      it 'returns only the amount of records requested' do
        create(:knowledge_graph_enabled_namespace)

        expect(described_class.with_limit(1).count).to eq(1)
      end
    end
  end

  describe '.created_at_by_root_namespace_id' do
    it 'returns when Orbit was turned on, for the top-level groups with Orbit on' do
      enabled_namespace = create(:knowledge_graph_enabled_namespace, namespace: namespace)

      expect(described_class.created_at_by_root_namespace_id([namespace.id, create(:group).id]))
        .to eq(namespace.id => enabled_namespace.reload.created_at)
    end
  end
end
