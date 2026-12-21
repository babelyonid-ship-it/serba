# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Emails::ArtifactRegistryPlanLapse, :aggregate_failures, feature_category: :artifact_registry do
  include EmailSpec::Matchers

  # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Records are loaded in the mailer
  let_it_be(:organization) { create(:organization, name: 'Acme') }
  let_it_be(:user) { create(:user, organization: organization) }
  let_it_be(:group) { create(:group, organization: organization, name: 'Acme Billing') }
  # rubocop:enable RSpec/FactoryBot/AvoidCreate

  let(:organization_id) { organization.id }
  let(:user_id) { user.id }
  let(:group_id) { nil }
  let(:renew_url) { Gitlab::Routing.url_helpers.subscription_portal_manage_url }
  let(:docs_url) { described_class::LAPSE_DOCS_URL }
  let(:text_body) { email.text_part.decoded }
  let(:html_body) { Capybara.string(email.html_part.body.decoded) }

  shared_examples 'an Artifact Central plan-lapse email' do
    it_behaves_like 'it should not have Gmail Actions links'
    it_behaves_like 'a user cannot unsubscribe through footer link'
    it_behaves_like 'appearance header and footer enabled'
    it_behaves_like 'appearance header and footer not enabled'

    it 'sends to the user with the subject, body, and links' do
      expect(email).to have_subject(subject_text)
      expect(email).to be_delivered_to([user.notification_email_or_default])
      expect(text_body).to include(body_text, renew_url, docs_url)
      expect(html_body).to have_link(href: renew_url)
      expect(html_body).to have_link(s_('ArtifactRegistry|Learn what happens next'), href: docs_url)
    end

    context 'when the recipient prefers another language' do
      let_it_be(:french_user) { create(:user, organization: organization, preferred_language: 'fr') } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Records are loaded in the mailer
      let(:user_id) { french_user.id }

      it 'builds the subject in the recipient locale' do
        expect(Gitlab::I18n).to receive(:with_user_locale).with(french_user).and_call_original

        expect(email).to have_subject(subject_text)
      end
    end

    context 'when the organization does not exist' do
      let(:organization_id) { non_existing_record_id }

      it 'sends nothing' do
        expect(email.message).to be_a(ActionMailer::Base::NullMail)
      end
    end

    context 'when the user does not exist' do
      let(:user_id) { non_existing_record_id }

      it 'sends nothing' do
        expect(email.message).to be_a(ActionMailer::Base::NullMail)
      end
    end

    context 'when the user cannot receive notifications' do
      let_it_be(:blocked_user) { create(:user, :blocked, organization: organization) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Records are loaded in the mailer
      let(:user_id) { blocked_user.id }

      it 'sends nothing' do
        expect(email.message).to be_a(ActionMailer::Base::NullMail)
      end
    end
  end

  shared_examples 'an Artifact Central plan-lapse email on GitLab.com' do
    let(:group_id) { group.id }
    let(:renew_url) { Gitlab::Routing.url_helpers.subscription_portal_renew_subscription_url(group.id) }

    it_behaves_like 'an Artifact Central plan-lapse email'

    context 'when the group does not exist' do
      let(:group_id) { non_existing_record_id }

      it 'sends nothing' do
        expect(email.message).to be_a(ActionMailer::Base::NullMail)
      end
    end
  end

  describe '#artifact_registry_plan_lapsed_email' do
    let(:suspension_date) { Date.new(2027, 1, 15) }

    subject(:email) { Notify.artifact_registry_plan_lapsed_email(organization_id, user_id, suspension_date, group_id) }

    context 'on Self-Managed and Dedicated' do
      let(:subject_text) { s_('ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central') }
      let(:body_text) do
        format(s_('ArtifactRegistry|The subscription for your GitLab instance no longer includes Artifact Central. ' \
          "Starting %{date}, you can pull and view your artifacts, but you can't push or change them."),
          date: 'January 15, 2027')
      end

      it_behaves_like 'an Artifact Central plan-lapse email'
    end

    context 'on GitLab.com' do
      let(:subject_text) { s_('ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central') }

      let(:body_text) do
        format(s_('ArtifactRegistry|The subscription for %{group_name} no longer includes Artifact Central. ' \
          "Starting %{date}, you can pull and view your artifacts, but you can't push or change them."),
          group_name: group.name, date: 'January 15, 2027')
      end

      it_behaves_like 'an Artifact Central plan-lapse email on GitLab.com'
    end

    it 'states the read-only date in both parts' do
      expect(email).to have_body_text('January 15, 2027').in_html_part
      expect(email).to have_body_text('January 15, 2027').in_text_part
    end

    context 'when the day has one digit' do
      let(:suspension_date) { '2027-01-05' }

      it 'accepts a date string and does not pad the day' do
        expect(email).to have_body_text('January 5, 2027').in_html_part
        expect(email).to have_body_text('January 5, 2027').in_text_part
      end
    end
  end

  describe '#artifact_registry_suspended_email' do
    subject(:email) { Notify.artifact_registry_suspended_email(organization_id, user_id, group_id) }

    context 'on Self-Managed and Dedicated' do
      let(:subject_text) { s_('ArtifactRegistry|Artifact Central is now read-only') }
      let(:body_text) do
        s_("ArtifactRegistry|The subscription for your GitLab instance no longer includes Artifact Central. " \
          "You can pull artifacts, but can't push new ones.")
      end

      it_behaves_like 'an Artifact Central plan-lapse email'
    end

    context 'on GitLab.com' do
      let(:subject_text) { s_('ArtifactRegistry|Artifact Central is now read-only') }

      let(:body_text) do
        format(s_("ArtifactRegistry|The subscription for %{group_name} no longer includes Artifact Central. " \
          "You can pull artifacts, but can't push new ones."), group_name: group.name)
      end

      it_behaves_like 'an Artifact Central plan-lapse email on GitLab.com'
    end

    context 'when the group name has HTML' do
      # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Records are loaded in the mailer
      let_it_be(:hostile_group) do
        create(:group, organization: organization).tap { |g| g.update_column(:name, '<b>Acme</b> & Co') }
      end
      # rubocop:enable RSpec/FactoryBot/AvoidCreate

      let(:group_id) { hostile_group.id }

      it 'escapes it in the HTML part and keeps it as typed in the text part' do
        expect(email.html_part.body.decoded).to include('&lt;b&gt;Acme&lt;/b&gt;')
        expect(email.html_part.body.decoded).not_to include('<b>Acme</b>')
        expect(text_body).to include('<b>Acme</b> & Co')
      end
    end

    it 'names no deletion date' do
      [text_body, html_body.text].each do |body|
        expect(body).not_to match(/delet/i)
        expect(body).not_to match(/\w+ \d{1,2}, \d{4}/)
      end
    end
  end
end
