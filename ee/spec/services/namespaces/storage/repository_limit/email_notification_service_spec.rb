# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Storage::RepositoryLimit::EmailNotificationService,
  feature_category: :consumables_cost_management do
  include NamespaceStorageHelpers
  using RSpec::Parameterized::TableSyntax

  describe 'execute' do
    let(:mailer) { ::Namespaces::Storage::RepositoryLimitMailer }
    let(:action_mailer) { instance_double(ActionMailer::MessageDelivery) }
    let(:owner) { build_stubbed(:user) }
    let(:group) do
      build_stubbed(
        :group,
        owner: owner,
        gitlab_subscription: build_stubbed(:gitlab_subscription, plan_code: Plan::ULTIMATE)
      )
    end

    let(:project_statistics) { build_stubbed(:project_statistics) }
    let(:project) { build_stubbed(:project, creator: owner, statistics: project_statistics, group: group) }

    shared_examples 'sends an out-of-storage notification' do
      before do
        allow(group).to receive_messages(
          owners_emails: [owner.email],
          actual_size_limit: actual_size_limit.megabytes,
          additional_purchased_storage_size: additional_purchased_storage_size,
          total_repository_size_excess: [repository_size - actual_size_limit, 0].max.megabytes
        )
        allow(project_statistics).to receive(:repository_size).and_return(repository_size.megabytes)
      end

      it 'sends an out-of-storage notification' do
        expect(mailer).to receive(:notify_out_of_storage)
        .with(
          project_name: project.name,
          recipients: [owner.email]
        )
        .and_return(action_mailer)
        expect(action_mailer).to receive(:deliver_later)

        described_class.execute(project)
      end
    end

    shared_examples 'does not send any notification' do
      before do
        allow(group).to receive_messages(
          owners_emails: [owner.email],
          actual_size_limit: actual_size_limit.megabytes,
          additional_purchased_storage_size: additional_purchased_storage_size,
          total_repository_size_excess: [repository_size - actual_size_limit, 0].max.megabytes
        )
        allow(project_statistics).to receive(:repository_size).and_return(repository_size.megabytes)
      end

      it 'does not send any notification' do
        expect(mailer).not_to receive(:notify_out_of_storage)
        expect(mailer).not_to receive(:notify_limit_warning)

        described_class.execute(project)
      end
    end

    context 'when in GitLab.com', :saas do
      before do
        allow_next_instance_of(PlanLimits) do |plan_limit|
          allow(plan_limit).to receive(:repository_size).and_return 1
        end
      end

      context 'when there is no available storage' do
        where(:actual_size_limit, :additional_purchased_storage_size, :repository_size) do
          100 | 0 | 101
          100 | 100 | 201
        end

        with_them do
          it_behaves_like 'sends an out-of-storage notification'
        end

        context 'and namespace is not subject to high limit' do
          let(:actual_size_limit) { 100 }
          let(:additional_purchased_storage_size) { 0 }
          let(:repository_size) { 200 }
          let(:group) do
            build_stubbed(
              :group,
              owner: owner,
              gitlab_subscription: build_stubbed(:gitlab_subscription, plan_code: Plan::FREE)
            )
          end

          it_behaves_like 'does not send any notification'
        end
      end

      context 'when available storage is ending' do
        where(:actual_size_limit, :additional_purchased_storage_size, :repository_size) do
          100 | 0 | 90
          100 | 0 | 99
          100 | 100 | 190
        end

        with_them do
          before do
            allow(group).to receive_messages(
              owners_emails: [owner.email],
              actual_size_limit: actual_size_limit.megabytes,
              additional_purchased_storage_size: additional_purchased_storage_size,
              total_repository_size_excess: [repository_size - actual_size_limit, 0].max.megabytes
            )
            allow(project_statistics).to receive(:repository_size).and_return(repository_size.megabytes)
          end

          it 'sends an approaching storage limit notification' do
            expect(mailer).to receive(:notify_limit_warning)
            .with(
              project_name: project.name,
              recipients: [owner.email]
            )
            .and_return(action_mailer)
            expect(action_mailer).to receive(:deliver_later)

            described_class.execute(project)
          end
        end
      end

      context 'when there is available storage' do
        where(:actual_size_limit, :additional_purchased_storage_size, :repository_size) do
          0   | 0 | 50
          100 | 0 | 50
          100 | 100 | 50
        end

        with_them do
          it_behaves_like 'does not send any notification'
        end
      end
    end

    context 'when the project is in a billed Organization', :saas do
      let_it_be(:billed_organization) { create(:organization) }
      let_it_be(:nominated_group_owner) { create(:user) }
      let_it_be_with_refind(:nominated_group) do
        create(:group, organization: billed_organization, owners: nominated_group_owner)
      end

      let_it_be(:other_group_owner) { create(:user) }
      let_it_be(:organization_owner) { create(:user) }
      let_it_be_with_refind(:organization_ownership) do
        create(:organization_owner, organization: billed_organization, user: organization_owner)
      end

      let_it_be_with_refind(:other_group) do
        create(:group, organization: billed_organization, owners: other_group_owner)
      end

      let_it_be_with_refind(:other_subgroup) { create(:group, parent: other_group) }
      let_it_be_with_refind(:other_project) { create(:project, namespace: other_subgroup) }

      before_all do
        create(:organization_gitlab_subscription, organization: billed_organization,
          gitlab_subscription: create(:gitlab_subscription, namespace: nominated_group))

        create(:project_statistics, project: create(:project, namespace: nominated_group),
          repository_size: 15.gigabytes)
        create(:project_statistics, project: other_project, repository_size: 30.gigabytes)

        create(:namespace_limit, namespace: nominated_group,
          additional_purchased_storage_size: 50.gigabytes / 1.megabyte)
        create(:namespace_limit, namespace: other_group, additional_purchased_storage_size: 1.gigabyte / 1.megabyte)
      end

      before do
        stub_ee_application_setting(repository_size_limit: 10.gigabytes)
        stub_feature_flags(organization_billing: billed_organization)

        # High limit eligibility follows the nominated group's plan and isn't what these examples cover.
        allow_next_instance_of(::Namespaces::Storage::RepositoryLimit::Enforcement) do |enforcement|
          allow(enforcement).to receive(:subject_to_high_limit?).and_return(true)
        end
      end

      it 'does not read the pooled excess when no top-level group has purchased storage' do
        nominated_group.namespace_limit.update!(additional_purchased_storage_size: 0)
        other_group.namespace_limit.update!(additional_purchased_storage_size: 0)
        root = Group.find(other_group.id)
        allow(other_project).to receive(:root_ancestor).and_return(root)

        expect(root).not_to receive(:actual_repository_size_excess)

        described_class.execute(other_project)
      end

      it 'does not read the pooled excess when the project is below 90% of its own limit' do
        other_project.statistics.update_columns(repository_size: 8.gigabytes)
        root = Group.find(other_group.id)
        allow(other_project).to receive(:root_ancestor).and_return(root)

        expect(root).not_to receive(:actual_repository_size_excess)
        expect(mailer).not_to receive(:notify_limit_warning)
        expect(mailer).not_to receive(:notify_out_of_storage)

        described_class.execute(other_project)
      end

      it 'does not send any notification when the pooled purchased storage covers the Organization excess' do
        expect(mailer).not_to receive(:notify_out_of_storage)
        expect(mailer).not_to receive(:notify_limit_warning)

        described_class.execute(other_project)
      end

      context 'when 25 GiB of excess uses up nearly all of the 27 GiB pool' do
        before do
          nominated_group.namespace_limit.update!(additional_purchased_storage_size: 26.gigabytes / 1.megabyte)
        end

        it 'sends an approaching storage limit notification to the Organization owners' do
          expect(mailer).to receive(:notify_limit_warning)
            .with(project_name: other_project.name, recipients: [organization_owner.email])
            .and_return(action_mailer)
          expect(action_mailer).to receive(:deliver_later)

          described_class.execute(other_project)
        end

        context 'when the cached pooled excess does not include the latest size change',
          :use_clean_rails_memory_store_caching do
          before do
            other_project.statistics.update_columns(repository_size: 20.gigabytes)
            Group.find(other_group.id).actual_repository_size_excess
            other_project.statistics.update_columns(repository_size: 30.gigabytes)
          end

          it 'still sends the approaching storage limit notification' do
            expect(mailer).to receive(:notify_limit_warning)
              .with(project_name: other_project.name, recipients: [organization_owner.email])
              .and_return(action_mailer)
            expect(action_mailer).to receive(:deliver_later)

            described_class.execute(other_project)
          end
        end

        context 'when the Organization has no owners' do
          before do
            organization_ownership.destroy!
          end

          it "sends it to the owners of the project's own top-level group, who can see the project" do
            expect(mailer).to receive(:notify_limit_warning)
              .with(project_name: other_project.name, recipients: [other_group_owner.email])
              .and_return(action_mailer)
            expect(action_mailer).to receive(:deliver_later)

            described_class.execute(other_project)
          end
        end
      end

      context 'when the nominated group has moved to another Organization with its purchased storage' do
        let_it_be(:new_organization_owner) { create(:user) }
        let_it_be(:new_organization) { create(:organization, owners: new_organization_owner) }

        before do
          nominated_group.update_columns(organization_id: new_organization.id)
        end

        it 'tells the owners of the Organization the pool belongs to that it is out of storage' do
          expect(mailer).to receive(:notify_out_of_storage)
            .with(project_name: other_project.name, recipients: [organization_owner.email])
            .and_return(action_mailer)
          expect(action_mailer).to receive(:deliver_later)

          described_class.execute(other_project)
        end
      end
    end

    context 'when in Self-Managed' do
      let(:actual_size_limit) { 100 }
      let(:additional_purchased_storage_size) { 0 }
      let(:repository_size) { 200 }

      it_behaves_like 'does not send any notification'
    end
  end
end
