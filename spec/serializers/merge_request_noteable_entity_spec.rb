# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestNoteableEntity, feature_category: :code_review_workflow do
  let_it_be_with_reload(:group) { create(:group) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- need to query from database

  let(:project) { build_stubbed(:project, namespace: group) }
  let(:user) { build_stubbed(:user) }
  let(:merge_request) { build_stubbed(:merge_request, source_project: project) }
  let(:request) { EntityRequest.new(current_user: user) }
  let(:entity) { described_class.new(merge_request, request: request).as_json }

  it 'does not expose new_blob_path or look up the source branch' do
    expect(merge_request).not_to receive(:source_branch_exists?)

    expect(entity).not_to have_key(:new_blob_path)
  end

  describe 'current_user' do
    subject { entity[:current_user] }

    context 'when the user has the permissions' do
      before do
        stub_ability(user, merge_request, create_note: true, update_merge_request: true, mark_note_as_internal: true)
      end

      it { is_expected.to include(can_create_note: true, can_update: true, can_create_confidential_note: true) }
    end

    context 'when the user does not have the permissions' do
      before do
        stub_ability(user, merge_request, create_note: false, update_merge_request: false, mark_note_as_internal: false)
      end

      it { is_expected.to include(can_create_note: false, can_update: false, can_create_confidential_note: false) }
    end
  end

  describe '#is_project_archived' do
    subject { entity[:is_project_archived] }

    context 'when project is not archived' do
      it { is_expected.to be(false) }
    end

    context 'when project is archived' do
      before do
        project.archived = true
      end

      it { is_expected.to be(true) }
    end

    context 'when project is in an archived group' do
      before_all do
        group.update!(archived: true)
      end

      it { is_expected.to be(true) }
    end
  end
end
