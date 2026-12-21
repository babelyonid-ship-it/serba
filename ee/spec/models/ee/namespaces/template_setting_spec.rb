# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::TemplateSetting, feature_category: :dap_code_review do
  describe '#checked_duo_template_project' do
    let(:group) { build_stubbed(:group) }
    let(:subgroup) { build_stubbed(:group, parent: group) }
    let(:other_group) { build_stubbed(:group) }
    let(:setting) { build_stubbed(:namespace_template_setting, namespace: group, duo_template_project: template) }

    subject(:checked_duo_template_project) { setting.checked_duo_template_project }

    before do
      group.traversal_ids = [group.id]
      subgroup.traversal_ids = [group.id, subgroup.id]
      other_group.traversal_ids = [other_group.id]
    end

    context 'when the project is in the namespace' do
      let(:template) { build_stubbed(:project, namespace: group) }

      it { is_expected.to eq(template) }
    end

    context 'when the project is in a subgroup of the namespace' do
      let(:template) { build_stubbed(:project, namespace: subgroup) }

      it { is_expected.to eq(template) }
    end

    context 'when the project is outside the namespace' do
      let(:template) { build_stubbed(:project, namespace: other_group) }

      it { is_expected.to be_nil }
    end

    context 'when there is no project' do
      let(:template) { nil }

      it { is_expected.to be_nil }
    end
  end
end
