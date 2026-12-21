# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::LinkedWorkItemRequirement, feature_category: :code_review_workflow do
  using RSpec::Parameterized::TableSyntax

  subject(:requirement) { described_class.new(project) }

  let_it_be_with_refind(:project) { create(:project) }

  describe '#available?' do
    where(:licensed, :flag_enabled, :result) do
      true  | true  | true
      true  | false | false
      false | true  | false
      false | false | false
    end

    with_them do
      before do
        stub_licensed_features(work_item_association_enforcement: licensed)
        stub_feature_flags(require_linked_work_item_to_merge: flag_enabled)
      end

      it { expect(requirement.available?).to be(result) }
    end

    context 'when the flag is on for another project only' do
      before do
        stub_licensed_features(work_item_association_enforcement: true)
        stub_feature_flags(require_linked_work_item_to_merge: create(:project))
      end

      it 'returns false' do
        expect(requirement.available?).to be(false)
      end
    end

    context 'when the flag is on for this project only' do
      before do
        stub_licensed_features(work_item_association_enforcement: true)
        stub_feature_flags(require_linked_work_item_to_merge: project)
      end

      it 'returns true' do
        expect(requirement.available?).to be(true)
      end
    end
  end

  describe '#enforced?' do
    where(:licensed, :setting, :result) do
      true  | true  | true
      true  | false | false
      false | true  | false
      false | false | false
    end

    with_them do
      before do
        stub_licensed_features(work_item_association_enforcement: licensed)
        project.project_setting.update!(prevent_merge_without_work_item: setting)
      end

      it { expect(requirement.enforced?).to be(result) }
    end
  end
end
