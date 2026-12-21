# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Email::Handler::CreateNoteOnIssuableHandler do
  include_context 'email shared context'

  let_it_be(:user) { create(:user, email: 'jake@example.com', incoming_email_token: 'auth_token') }
  let_it_be(:namespace) { create(:namespace, path: 'gitlabhq') }
  let_it_be_with_reload(:project) { create(:project, :public, namespace: namespace, path: 'gitlabhq') }

  let!(:noteable) { create(:issue, project: project) }
  let(:to_address) do
    "incoming+#{project.full_path_slug}-#{project.project_id}-#{user.incoming_email_token}-issue-#{noteable.iid}" \
      "@incoming.example.com"
  end

  let(:email_raw) do
    email_with_body(
      <<~BODY
        This should create a new comment on the issue.

        - Jake out

        > This quoted content will be included in the comment.
      BODY
    )
  end

  def email_with_body(body)
    <<~EMAIL
      From: Jake the Dog <#{user.email}>
      To: #{to_address}
      Subject: New Issue comment by email
      Message-ID: <some-id@example.com>

      #{body}
    EMAIL
  end

  def quoted_tail
    <<~BODY
      On Sun, Jun 9, 2013 at 1:39 PM, Finn <finn@example.org> wrote:
      > Adventure Time is the worst show ever.
    BODY
  end

  before do
    stub_incoming_email_setting(enabled: true, address: "incoming+%{key}@incoming.example.com")
    stub_config_setting(host: 'localhost')
  end

  it_behaves_like 'reply processing shared examples'

  it_behaves_like 'note handler shared examples', true do
    let_it_be(:recipient) { user }

    let(:update_commands_only) { email_with_body('/close') }
    let(:no_content) { email_with_body(quoted_tail) }
    let(:commands_in_reply) { email_with_body("Cool!\n\n/close\n/todo\n\n#{quoted_tail}") }

    let(:with_quick_actions) do
      email_with_body("This is the greatest show ever created.\n\n- Jake out\n\n/close\n/title test\n\n#{quoted_tail}")
    end
  end

  context 'when the recipient address does not include a mail key' do
    let(:to_address) { 'incoming+@incoming.example.com' }

    it 'raises an UnknownIncomingEmail' do
      expect { receiver.execute }.to raise_error(Gitlab::Email::UnknownIncomingEmail)
    end
  end

  it_behaves_like 'an incoming email handler that rate limits note creation' do
    let(:rate_limited_author) { user }
    let(:rate_limited_external_author) { nil }
  end

  context 'when issue is confidential' do
    before do
      noteable.update_attribute(:confidential, true)
    end

    it_behaves_like 'checks permissions on noteable examples'
  end

  context 'when everything is fine' do
    before do
      setup_attachment
    end

    it_behaves_like 'an incoming email handler that logs its execution' do
      let(:expected_log_namespace) { project.project_namespace }
      let(:expected_additional_log_data) { { Labkit::Fields::GL_PROJECT_ID => project.id } }
    end
  end
end
