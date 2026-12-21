# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Users::IdentityVerification::AuthorizeCi, :saas, feature_category: :instance_resiliency do
  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:project) { create(:project) }

  describe '#authorize_run_jobs!' do
    subject(:authorize) { described_class.new(user: user, project: project).authorize_run_jobs! }

    shared_examples 'logs the failure and raises an exception' do
      let(:reason) { nil }

      before do
        allow(::Gitlab::AppLogger).to receive(:info)
      end

      specify :aggregate_failures do
        expect(::Gitlab::AppLogger)
          .to receive(:info)
          .with(
            message: 'Identity verification is required in order to run CI jobs',
            class: described_class.name,
            project_path: project.full_path,
            user_id: user.id,
            user_type: user.user_type,
            created_by_id: user.created_by_id,
            identity_verification_failure_reason: reason,
            plan: 'free')

        expect { authorize }.to raise_error(::Users::IdentityVerification::Error, error_message)
      end
    end

    context 'when the user is nil' do
      let(:user) { nil }

      before do
        allow_next_instance_of(described_class) do |instance|
          allow(instance).to receive(:authorize_identity_verification!).and_raise(::Users::IdentityVerification::Error)
        end
      end

      it { expect { authorize }.not_to raise_error }
    end

    context 'when shared runners are not enabled' do
      before do
        allow(project).to receive(:shared_runners_enabled).and_return(false)
        allow_next_instance_of(described_class) do |instance|
          allow(instance).to receive(:authorize_identity_verification!).and_raise(::Users::IdentityVerification::Error)
        end
      end

      it { expect { authorize }.not_to raise_error }
    end

    context 'when identity verification is required' do
      context 'when user identity is verified' do
        before do
          allow(user).to receive(:identity_verified?).and_return(true)
        end

        it { expect { authorize }.not_to raise_error }
      end

      context 'when user identity is not verified' do
        before do
          travel_to(IdentityVerifiable::IDENTITY_VERIFICATION_FOR_SERVICE_ACCOUNTS_FROM_DATE)
          allow(user).to receive(:identity_verified?).and_return(false)
        end

        it_behaves_like 'logs the failure and raises an exception' do
          let(:error_message) { 'Identity verification is required in order to run CI jobs' }
        end

        context 'when the user is a service account with an unverified creator' do
          let(:user) do
            create(:service_account, created_by: create(:user, :with_sign_ins, :identity_verification_eligible))
          end

          it_behaves_like 'logs the failure and raises an exception' do
            let(:error_message) do
              'Identity verification is required in order to run CI jobs. ' \
                "The user who created #{user.username} must verify their account."
            end

            let(:reason) { :creator_unverified }
          end
        end

        context 'when the user is a service account created by an internal bot' do
          let(:owner) { create(:user, :with_sign_ins, :identity_verification_eligible) }
          let(:user) do
            create(:service_account, created_by: create(:user, :admin_bot),
              provisioned_by_group: create(:group, owners: owner))
          end

          it_behaves_like 'logs the failure and raises an exception' do
            let(:error_message) do
              'Identity verification is required in order to run CI jobs. ' \
                'An Owner of the top-level group or personal namespace must verify their account.'
            end

            let(:reason) { :namespace_owner_unverified }
          end

          context 'when the service account has no provisioning group or project' do
            let(:user) { create(:service_account, created_by: create(:user, :admin_bot)) }

            it_behaves_like 'logs the failure and raises an exception' do
              let(:error_message) do
                'Identity verification is required in order to run CI jobs. ' \
                  "The user who created #{user.username} can't verify their account. " \
                  "A verified user must create a new service account."
              end

              let(:reason) { :creator_unavailable }
            end
          end
        end

        context 'when the user is a service account without a creator' do
          let(:user) { create(:service_account) }

          it_behaves_like 'logs the failure and raises an exception' do
            let(:error_message) do
              'Identity verification is required in order to run CI jobs. ' \
                "The user who created #{user.username} can't verify their account. " \
                "A verified user must create a new service account."
            end

            let(:reason) { :creator_unavailable }
          end
        end

        context 'when the user is a service account with a banned creator' do
          let(:user) { create(:service_account, created_by: create(:user, :banned)) }

          it_behaves_like 'logs the failure and raises an exception' do
            let(:error_message) do
              'Identity verification is required in order to run CI jobs. ' \
                "The user who created #{user.username} can't verify their account. " \
                "A verified user must create a new service account."
            end

            let(:reason) { :creator_unavailable }
          end
        end

        context 'when the user is a project bot without a creator' do
          let(:user) { create(:user, :project_bot) }

          it_behaves_like 'logs the failure and raises an exception' do
            let(:error_message) do
              'Identity verification is required in order to run CI jobs. ' \
                "The user who created #{user.username} can't verify their account. " \
                "A verified user must create a new access token."
            end

            let(:reason) { :creator_unavailable }
          end
        end

        context 'when the application setting is disabled' do
          before do
            stub_application_setting(ci_requires_identity_verification_on_free_plan: false)
          end

          it { expect { authorize }.not_to raise_error }
        end

        context 'when root namespace has a paid plan' do
          let_it_be(:ultimate_group) { create(:group_with_plan, :public, plan: :ultimate_plan) }
          let_it_be(:project) { create(:project, group: ultimate_group) }

          it { expect { authorize }.not_to raise_error }
        end

        context 'when root namespace has purchased compute minutes' do
          before do
            project.namespace.update!(extra_shared_runners_minutes_limit: 100)
            project.namespace.clear_memoization(:ci_minutes_usage)
          end

          it { expect { authorize }.not_to raise_error }
        end
      end
    end
  end

  shared_examples 'verifying identity' do
    context 'when user identity is verified' do
      before do
        allow(user).to receive(:identity_verified?).and_return(true)
      end

      it { is_expected.to be(true) }
    end

    context 'when user identity is not verified' do
      before do
        allow(user).to receive(:identity_verified?).and_return(false)
      end

      it { is_expected.to be(false) }

      context 'when the application setting is disabled' do
        before do
          stub_application_setting(ci_requires_identity_verification_on_free_plan: false)
        end

        it { is_expected.to be(true) }
      end

      context 'when user identity is verified' do
        before do
          allow(user).to receive(:identity_verified?).and_return(true)
        end

        it { is_expected.to be(true) }
      end

      context 'when root namespace has a paid plan' do
        let_it_be(:group) { create(:group, :public) }
        let_it_be(:project) { create(:project, group: group) }
        let(:plan_name) { :ultimate_plan }

        before do
          create(:gitlab_subscription, namespace: group, hosted_plan: create(plan_name), trial: false)
        end

        it { is_expected.to be(true) }

        context "with OSS plan" do
          let(:plan_name) { :opensource_plan }

          it { is_expected.to be(false) }
        end
      end

      context 'when root namespace has purchased compute minutes' do
        before do
          project.namespace.update!(extra_shared_runners_minutes_limit: 100)
          project.namespace.clear_memoization(:ci_minutes_usage)
        end

        it { is_expected.to be(true) }
      end
    end
  end

  describe '#user_can_run_jobs?' do
    subject { described_class.new(user: user, project: project).user_can_run_jobs? }

    context 'when project shared runners are disabled' do
      before do
        allow(project).to receive(:shared_runners_enabled).and_return(false)
      end

      it { is_expected.to be(true) }
    end

    context 'when project shared runners enabled' do
      before do
        allow(project).to receive(:shared_runners_enabled).and_return(true)
      end

      it_behaves_like 'verifying identity'
    end
  end

  describe '#user_can_enable_shared_runners?' do
    subject { described_class.new(user: user, project: project).user_can_enable_shared_runners? }

    it_behaves_like 'verifying identity'
  end
end
