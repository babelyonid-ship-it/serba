# frozen_string_literal: true

require 'spec_helper'

RSpec.describe NoteEntity, feature_category: :team_planning do
  include Gitlab::Routing

  # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Persisted records required
  let_it_be(:note, freeze: false) { create(:note) }
  let_it_be(:user) { create(:user) }
  let_it_be(:email) { 'user@example.com' }
  # rubocop:enable RSpec/FactoryBot/AvoidCreate

  let(:request) { double('request', current_user: user, noteable: note.noteable) }

  let(:entity) { described_class.new(note, request: request) }
  let(:obfuscated_email) { 'us*****@e*****.c**' }

  subject(:entity_hash) { entity.as_json }

  it_behaves_like 'note entity'

  context 'when the current user is the note author' do
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Persisted records required
    let_it_be(:project) { create(:project) }
    let_it_be(:author) { create(:user, developer_of: project) }
    let_it_be(:authored_note) { create(:note, project: project, author: author) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    let(:request) { double('request', current_user: author, noteable: authored_note.noteable) }
    let(:entity) { described_class.new(authored_note, request: request) }

    it 'lets them edit the note' do
      expect(entity_hash[:current_user][:can_edit]).to be(true)
    end
  end

  describe 'current_user permissions' do
    context 'when the user is a guest' do
      let_it_be(:guest) { create(:user, guest_of: note.project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real membership

      let(:request) { double('request', current_user: guest, noteable: note.noteable) }

      it { expect(entity_hash[:current_user][:can_award_emoji]).to be(true) }
    end

    context 'when the user is not a member of the private project' do
      it { expect(entity_hash[:current_user][:can_award_emoji]).to be(false) }
    end

    context 'with a resolvable note' do
      let_it_be(:resolvable_note) { create(:diff_note_on_merge_request) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- resolvable notes need a persisted merge request

      let(:request) { double('request', current_user: user, noteable: resolvable_note.noteable) }
      let(:entity) { described_class.new(resolvable_note, request: request) }

      context 'when the user is a developer' do
        let_it_be(:developer) { create(:user, developer_of: resolvable_note.project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- needs a real membership

        let(:request) { double('request', current_user: developer, noteable: resolvable_note.noteable) }

        it { expect(entity_hash[:current_user][:can_resolve]).to be(true) }
      end

      context 'when the user is not a member of the private project' do
        it { expect(entity_hash[:current_user][:can_resolve]).to be(false) }
      end
    end
  end

  context 'when note from external participant', feature_category: :service_desk do
    let!(:note_metadata) { build(:note_metadata, note: note) }

    subject { entity.as_json[:external_author] }

    it_behaves_like 'a field with obfuscated email address'
  end

  context 'when system note with issue_email_participants action', feature_category: :service_desk do
    let_it_be(:note_text) { "added #{email}" }
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Notes::RenderService updates #note and #cached_markdown_version
    let_it_be_with_reload(:note) { create(:note, :system, note: note_text, author: create(:support_bot)) }

    let_it_be(:system_note_metadata) { create(:system_note_metadata, note: note, action: :issue_email_participants) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    describe 'note' do
      subject { entity_hash[:note] }

      it_behaves_like 'a field with obfuscated email address'
    end

    describe 'note_html' do
      subject { entity_hash[:note_html] }

      it_behaves_like 'a field with obfuscated email address'
    end
  end
end
