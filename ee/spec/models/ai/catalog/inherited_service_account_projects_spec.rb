# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::InheritedServiceAccountProjects, feature_category: :workflow_catalog do
  let_it_be_with_refind(:root_group) { create(:group) }
  let_it_be_with_refind(:project) { create(:project, group: create(:group, parent: root_group)) }
  let_it_be_with_refind(:other_project) { create(:project, group: root_group) }
  let_it_be(:flow) { create(:ai_catalog_flow, :public, project: create(:project, group: root_group)) }

  let(:item) { flow }
  let(:item_consumer) do
    build_stubbed(:ai_catalog_item_consumer, :inheritance, group: root_group, item: item,
      service_account_id: non_existing_record_id)
  end

  subject(:rule) { described_class.new(item_consumer) }

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    root_group.namespace_settings.update!(duo_custom_flows_enabled: true)
  end

  describe '#allowed_for_group?' do
    it { expect(rule.allowed_for_group?).to be(true) }

    context 'when the consumer is not an inheritance consumer' do
      let(:item_consumer) { build_stubbed(:ai_catalog_item_consumer, project: project, item: item) }

      it { expect(rule.allowed_for_group?).to be(false) }
    end

    context 'when the consumer has no service account' do
      let(:item_consumer) do
        build_stubbed(:ai_catalog_item_consumer, :inheritance, group: root_group, item: item, service_account: nil)
      end

      it { expect(rule.allowed_for_group?).to be(false) }
    end

    context 'when the top-level group does not allow the item' do
      before do
        root_group.namespace_settings.update!(duo_custom_flows_enabled: false)
      end

      it { expect(rule.allowed_for_group?).to be(false) }
    end

    context 'when the AI Catalog is not available for the top-level group' do
      before do
        allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(root_group, :ai_catalog).and_return(false)
      end

      it { expect(rule.allowed_for_group?).to be(false) }
    end
  end

  describe '#allowed' do
    subject(:allowed) { rule.allowed([project, other_project]) }

    it 'returns the projects with Duo on' do
      other_project.project_setting.update!(duo_features_enabled: false)

      expect(allowed).to contain_exactly(project)
    end

    it 'leaves out the projects in a subgroup that turns Duo off and locks it' do
      project.group.namespace_settings.update!(duo_features_enabled: false, lock_duo_features_enabled: true)

      expect(allowed).to contain_exactly(other_project)
    end

    context 'when the group does not allow the item' do
      before do
        root_group.namespace_settings.update!(duo_custom_flows_enabled: false)
      end

      it { is_expected.to be_empty }
    end

    context 'when a project turns flow execution off' do
      before do
        other_project.project_setting.update!(duo_remote_flows_enabled: false)
      end

      it { is_expected.to contain_exactly(project) }

      context 'when the item is an agent' do
        let(:item) { build_stubbed(:ai_catalog_agent, :public) }

        it { is_expected.to contain_exactly(project, other_project) }
      end
    end

    it 'leaves out the projects in a subgroup that turns flow execution off' do
      project.group.namespace_settings.update!(duo_remote_flows_enabled: false)

      expect(allowed).to contain_exactly(other_project)
    end

    context 'when the item is a third-party flow' do
      let(:item) { build_stubbed(:ai_catalog_third_party_flow, :public) }

      before do
        root_group.namespace_settings.update!(duo_external_agents_enabled: true)
      end

      it { is_expected.to contain_exactly(project, other_project) }

      context 'when third-party flows are not available for the top-level group' do
        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(root_group, :ai_catalog_third_party_flows).and_return(false)
        end

        it { is_expected.to be_empty }
      end
    end

    it 'does not run more queries for more projects' do
      # Warm up the consumer's group lookups, so the control counts only the per-project queries.
      described_class.new(item_consumer).allowed(Project.id_in(project))
      control = ActiveRecord::QueryRecorder.new { described_class.new(item_consumer).allowed(Project.id_in(project)) }

      create_list(:project, 2, group: create(:group, parent: root_group))

      expect { described_class.new(item_consumer).allowed(Project.for_group_and_its_subgroups(root_group)) }
        .not_to exceed_query_limit(control)
    end
  end
end
