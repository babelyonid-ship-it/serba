# frozen_string_literal: true

require 'spec_helper'

RSpec.describe EmailsOnPushWorker, :mailer, feature_category: :source_code_management do
  include EmailSpec::Matchers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user) }

  let(:data) { Gitlab::DataBuilder::Push.build_sample(project, user) }
  let(:recipients) { user.email }
  let(:perform) { worker.perform(project.id, recipients, data.stringify_keys) }
  let(:email) { ActionMailer::Base.deliveries.last }

  subject(:worker) { described_class.new }

  describe "#perform" do
    context "when push is a new branch" do
      before do
        data_new_branch = data.stringify_keys.merge("before" => Gitlab::Git::SHA1_BLANK_SHA)

        worker.perform(project.id, recipients, data_new_branch)
      end

      it "sends a mail with the correct subject" do
        expect(email.subject).to include("Pushed new branch")
      end

      it "sends the mail to the correct recipient" do
        expect(email.to).to eq([user.email])
      end
    end

    context "when push is a deleted branch" do
      before do
        data_deleted_branch = data.stringify_keys.merge("after" => Gitlab::Git::SHA1_BLANK_SHA)

        worker.perform(project.id, recipients, data_deleted_branch)
      end

      it "sends a mail with the correct subject" do
        expect(email.subject).to include("Deleted branch")
      end

      it "sends the mail to the correct recipient" do
        expect(email.to).to eq([user.email])
      end
    end

    context "when push is a force push to delete commits" do
      before do
        data_force_push = data.stringify_keys.merge(
          "after" => data[:before],
          "before" => data[:after]
        )

        worker.perform(project.id, recipients, data_force_push)
      end

      it "sends a mail with the correct subject" do
        expect(email.subject).to include('adds bar folder and branch-test text file')
      end

      it "mentions force pushing in the body" do
        expect(email).to have_body_text("force push")
      end

      it "sends the mail to the correct recipient" do
        expect(email.to).to eq([user.email])
      end
    end

    context "when push rewinds the branch" do
      let(:data_force_push) do
        data.stringify_keys.merge("after" => data[:before], "before" => data[:after])
      end

      it "passes the diff refs of the reverse compare and looks up the merge base once" do
        expect(worker).to receive(:send_email).with(
          user.email,
          project.id,
          hash_including(
            reverse_compare: true,
            diff_refs: have_attributes(base_sha: data[:before], start_sha: data[:before], head_sha: data[:after])
          )
        )
        found_project = Project.find(project.id)
        allow(Project).to receive(:find).with(project.id).and_return(found_project)
        expect(found_project.repository).to receive(:merge_base).once.and_call_original

        worker.perform(project.id, recipients, data_force_push)
      end
    end

    context "when before and after are the same" do
      it "does not send a mail or look up the merge base" do
        expect(worker).not_to receive(:send_email)
        found_project = Project.find(project.id)
        allow(Project).to receive(:find).with(project.id).and_return(found_project)
        expect(found_project.repository).not_to receive(:merge_base)

        expect(worker.perform(project.id, recipients, data.stringify_keys.merge("before" => data[:after]))).to be(false)
      end
    end

    context "when there are no errors in sending" do
      before do
        perform
      end

      it "sends a mail with the correct subject" do
        expect(email.subject).to include('adds bar folder and branch-test text file')
      end

      it "does not mention force pushing in the body" do
        expect(email).not_to have_body_text("force push")
      end

      it "sends the mail to the correct recipient" do
        expect(email.to).to eq([user.email])
      end
    end

    context "when there is an SMTP error" do
      before do
        allow(Notify).to receive(:repository_push_email).and_raise(Net::SMTPFatalError.new(nil))
        allow(worker).to receive_message_chain(:logger, :info)
        perform
      end

      it "gracefully handles an input SMTP error" do
        expect(ActionMailer::Base.deliveries).to be_empty
      end
    end

    context "when there are multiple recipients" do
      before do
        # This is a hack because we modify the mail object before sending, for efficiency,
        # but the TestMailer adapter just appends the objects to an array. To clone a mail
        # object, create a new one!
        #   https://github.com/mikel/mail/issues/314#issuecomment-12750108
        allow_next_instance_of(Mail::TestMailer) do |mailer|
          allow(mailer).to receive(:deliver!).and_wrap_original do |original, mail|
            original.call(Mail.new(mail.encoded))
          end
        end
      end

      context "with mixed-case recipient" do
        let(:recipients) { user.email.upcase }

        it "retains the case" do
          perform

          expect(email_recipients).to contain_exactly(recipients)
        end
      end

      context "when the recipient addresses are a list of email addresses" do
        let(:recipients) do
          1.upto(5).map { |i| user.email.sub('@', "+#{i}@") }.join("\n")
        end

        it "sends the mail to each of the recipients" do
          perform

          expect(email_recipients).to match_array(recipients.split)
        end

        it "only generates the mail once" do
          expect(Notify).to receive(:repository_push_email).once.and_call_original
          expect(Premailer::Rails::CustomizedPremailer).to receive(:new).once.and_call_original

          perform
        end

        context 'when SMIME signing is enabled' do
          include SmimeHelper

          before :context do
            @root_ca = generate_root
            @cert = generate_cert(signer_ca: @root_ca)
          end

          let(:certificate) do
            Gitlab::X509::Certificate.new(@cert[:key], @cert[:cert])
          end

          before do
            allow(Gitlab::Email::Hook::SmimeSignatureInterceptor).to receive(:certificate).and_return(certificate)

            Mail.register_interceptor(Gitlab::Email::Hook::SmimeSignatureInterceptor)
          end

          after do
            Mail.unregister_interceptor(Gitlab::Email::Hook::SmimeSignatureInterceptor)
          end

          it 'does not sign the email multiple times' do
            perform

            ActionMailer::Base.deliveries.each do |mail|
              expect(mail.header['Content-Type'].value).to match('multipart/signed').and match('protocol="application/x-pkcs7-signature"')

              expect(mail.to_s.scan(/Content-Disposition: attachment;\r\n filename=smime.p7s/).size).to eq(1)
            end
          end
        end
      end

      context "when recipients are invalid" do
        let(:recipients) { "invalid\n\nrecipients" }

        it "ignores them" do
          perform

          expect(ActionMailer::Base.deliveries).to be_empty
        end
      end

      context "when the recipient addresses contains angle brackets and are separated by spaces" do
        let(:recipients) { "John Doe <johndoe@example.com> Jane Doe <janedoe@example.com>" }

        it "accepts emails separated by whitespace" do
          perform

          expect(email_recipients).to contain_exactly("johndoe@example.com", "janedoe@example.com")
        end
      end

      context "when the recipient addresses contain a mix of emails with and without angle brackets" do
        let(:recipients) { "johndoe@example.com Jane Doe <janedoe@example.com>" }

        it "accepts both kind of emails" do
          perform

          expect(email_recipients).to contain_exactly("johndoe@example.com", "janedoe@example.com")
        end
      end

      context "when the recipient addresses contains angle brackets and are separated by newlines" do
        let(:recipients) { "John Doe <johndoe@example.com>\nJane Doe <janedoe@example.com>" }

        it "accepts emails separated by newlines" do
          perform

          expect(email_recipients).to contain_exactly("johndoe@example.com", "janedoe@example.com")
        end
      end

      context 'when the recipient addresses contains duplicates' do
        let(:recipients) { 'non@dubplicate.com Duplic@te.com duplic@te.com Duplic@te.com duplic@Te.com' }

        it 'deduplicates recipients while treating the domain part as case-insensitive' do
          perform

          expect(email_recipients).to contain_exactly('non@dubplicate.com', 'Duplic@te.com')
        end
      end

      context "with namespace outbound email limits", :clean_gitlab_redis_rate_limiting do
        let_it_be_with_reload(:plan_limits) { create(:plan_limits, :default_plan) }

        def addresses(count, prefix)
          Array.new(count) { |i| "#{prefix}-#{i + 1}@example.com" }
        end

        def push_to(addresses)
          ActionMailer::Base.deliveries.clear
          worker.perform(project.id, addresses.join("\n"), data.stringify_keys)
          email_recipients
        end

        context "with an hourly limit of 10 and a daily limit of 15" do
          before do
            plan_limits.update!(service_desk_outbound_emails_per_hour: 10, service_desk_outbound_emails_per_day: 15)
          end

          it "sends a large push to the first 10 only, leaving 5 of the daily budget once the hourly limit is lifted" do
            big_push = addresses(30, 'big')

            expect(push_to(big_push)).to eq(big_push.first(10))

            plan_limits.update!(service_desk_outbound_emails_per_hour: 0)
            next_push = addresses(10, 'next')

            expect(push_to(next_push)).to eq(next_push.first(5))
          end
        end

        context "with an hourly limit of 10" do
          before do
            plan_limits.update!(service_desk_outbound_emails_per_hour: 10)
          end

          it "sends a push only to the recipients that fit the hour's remaining budget" do
            push_to(addresses(8, 'earlier'))
            push = addresses(3, 'push')

            expect(push_to(push)).to eq(push.first(2))
          end

          it "sends a push that exactly uses up the hour's remaining budget to everyone" do
            push_to(addresses(8, 'earlier'))
            push = addresses(2, 'push')

            expect(push_to(push)).to eq(push)
          end

          it "sends nothing once the hour's budget is used up" do
            push_to(addresses(10, 'earlier'))

            expect(push_to(addresses(3, 'push'))).to be_empty
          end
        end

        context "when both limits are 0" do
          it "sends the push to every recipient" do
            push = addresses(5, 'push')

            expect(push_to(push)).to eq(push)
          end
        end
      end
    end

    context "with rate limiting" do
      let(:recipients) { 1.upto(3).map { |i| user.email.sub('@', "+#{i}@") }.join("\n") }

      context "when the namespace is over its outbound email limit" do
        before do
          allow_next_instance_of(::Gitlab::Email::NamespaceRateLimiter) do |limiter|
            allow(limiter).to receive(:allowed_recipients!).and_return([])
          end
        end

        it "sends no mail", :aggregate_failures do
          expect(worker).not_to receive(:send_email)

          perform

          expect(ActionMailer::Base.deliveries).to be_empty
        end

        it "passes the limiter every valid recipient" do
          expect_next_instance_of(::Gitlab::Email::NamespaceRateLimiter) do |limiter|
            expect(limiter).to receive(:allowed_recipients!).with(recipients.split).and_return([])
          end

          perform
        end

        it "builds the limiter scoped to the root namespace with the Email on Push buckets" do
          expect(::Gitlab::Email::NamespaceRateLimiter).to receive(:new).with(
            a_hash_including(
              root_namespace: project.root_namespace,
              hourly_bucket: :emails_on_push_outbound_emails_per_hour,
              daily_bucket: :emails_on_push_outbound_emails_per_day
            )
          ).and_call_original

          perform
        end

        # A Sidekiq retry re-runs perform, which recharges the batch rather
        # than reusing a prior attempt's result. Pins that intended behaviour
        # so a future change caching the limiter can't silently drop it.
        #
        it "charges the limiter again on every attempt" do
          expect(::Gitlab::Email::NamespaceRateLimiter).to receive(:new).twice.and_call_original

          2.times { worker.perform(project.id, recipients, data.stringify_keys) }
        end
      end

      context "when the namespace is under its outbound email limit" do
        before do
          allow_next_instance_of(::Gitlab::Email::NamespaceRateLimiter) do |limiter|
            allow(limiter).to receive(:allowed_recipients!) { |list| list }
          end
        end

        it "sends mail to every recipient" do
          perform

          expect(email_recipients).to match_array(recipients.split)
        end
      end

      context "when the limiter allows only some recipients" do
        before do
          allow_next_instance_of(::Gitlab::Email::NamespaceRateLimiter) do |limiter|
            allow(limiter).to receive(:allowed_recipients!) { |list| list.first(2) }
          end
        end

        it "sends mail only to the allowed recipients" do
          perform

          expect(email_recipients).to match_array(recipients.split.first(2))
        end
      end
    end
  end
end
