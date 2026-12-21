# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RapidDiffs::NoteEntity, feature_category: :code_review_workflow do
  # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the entity reads the note's noteable and discussion
  let_it_be(:user) { create(:user) }
  let_it_be(:note) { create(:discussion_note_on_merge_request) }
  # rubocop:enable RSpec/FactoryBot/AvoidCreate

  let(:request) { double('request', current_user: user, noteable: note.noteable) } # rubocop:disable RSpec/VerifiedDoubles -- EntityRequest uses define_singleton_method

  subject(:current_user_permissions) { described_class.new(note, request: request).as_json[:current_user] }

  context 'when the user is a maintainer' do
    let_it_be(:maintainer) { create(:user, maintainer_of: note.project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real membership

    let(:request) { double('request', current_user: maintainer, noteable: note.noteable) } # rubocop:disable RSpec/VerifiedDoubles -- EntityRequest uses define_singleton_method

    it { is_expected.to include(can_edit: true, can_award_emoji: true) }
  end

  context 'when the user is not a member of the private project' do
    it { is_expected.to include(can_edit: false, can_award_emoji: false) }
  end
end
