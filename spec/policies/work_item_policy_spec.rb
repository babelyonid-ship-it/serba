# frozen_string_literal: true

require 'spec_helper'

# rubocop:disable Layout/LineLength -- defined a work item for every case
RSpec.describe WorkItemPolicy, :aggregate_failures, feature_category: :team_planning do
  let_it_be(:private_group) { create(:group, :private) }
  let_it_be(:public_group) { create(:group, :public) }
  let_it_be(:private_project) { create(:project, :private, group: private_group) }
  let_it_be(:public_project) { create(:project, :public, group: public_group) }

  let_it_be(:admin) { create(:user, :admin) }
  let_it_be(:non_member_user) { create(:user) }
  let_it_be(:author) { create(:user) }
  let_it_be(:assignee) { create(:user) }

  let_it_be(:guest) { create(:user, guest_of: [private_project, public_project]) }
  let_it_be(:guest_author) { create(:user, guest_of: [private_project, public_project]) }
  let_it_be(:planner) { create(:user, planner_of: [private_project, public_project]) }
  let_it_be(:reporter) { create(:user, reporter_of: [private_project, public_project]) }
  let_it_be(:owner) { create(:user, owner_of: [private_project, public_project]) }

  let_it_be(:group_guest) { create(:user, guest_of: [private_group, public_group]) }
  let_it_be(:group_planner) { create(:user, planner_of: [private_group, public_group]) }
  let_it_be(:group_guest_author) { create(:user, guest_of: [private_group, public_group]) }
  let_it_be(:group_reporter) { create(:user, reporter_of: [private_group, public_group]) }

  def permissions(user, work_item)
    described_class.new(user, work_item)
  end

  before do
    stub_application_setting(akismet_enabled: true)
  end

  context 'with project level work items' do
    context 'with private project' do
      let_it_be(:project_work_item) { create(:work_item, project: private_project, user_agent_detail: create(:user_agent_detail)) }
      let_it_be(:project_confidential_work_item) { create(:work_item, confidential: true, project: private_project, user_agent_detail: create(:user_agent_detail)) }
      let_it_be(:authored_project_work_item) { create(:work_item, project: private_project, author: guest_author) }
      let_it_be(:authored_project_confidential_work_item) { create(:work_item, confidential: true, project: private_project, author: guest_author) }
      let(:not_persisted_project_work_item) { build(:work_item, project: private_project) }
      let_it_be(:incident) { create(:work_item, :incident, project: private_project) }

      let_it_be(:incident_work_item) { create(:work_item, :incident, project: private_project) }

      let_it_be(:support_bot) { Users::Internal.in_organization(private_project.organization_id).support_bot }

      it_behaves_like 'checks abilities for project level work items'

      context 'when checking non-member abilities' do
        context 'with non_member_user on project_work_item' do
          subject { permissions(non_member_user, project_work_item) }

          it 'denies the permissions' do
            expect_disallowed(
              :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
              :update_work_item_hierarchy, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :report_spam, :move_work_item, :clone_work_item
            )
          end

          it 'denies summarize_comments', if: Gitlab.ee? do
            expect_disallowed(:summarize_comments)
          end
        end

        context 'with non_member_user on project_confidential_work_item' do
          subject { permissions(non_member_user, project_confidential_work_item) }

          it 'denies the permissions' do
            expect_disallowed(
              :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
              :update_work_item_hierarchy, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :report_spam, :move_work_item, :clone_work_item
            )
          end

          it 'denies summarize_comments', if: Gitlab.ee? do
            expect_disallowed(:summarize_comments)
          end
        end
      end

      context 'when checking non-admin abilities for spam reporting' do
        context 'with guest on project_work_item' do
          subject { permissions(guest, project_work_item) }

          it { expect_disallowed(:report_spam) }
        end

        context 'with non_member_user on project_work_item' do
          subject { permissions(non_member_user, project_work_item) }

          it { expect_disallowed(:report_spam) }
        end
      end

      context 'when checking admin abilities for spam reporting', :enable_admin_mode do
        context 'with admin on project_work_item' do
          subject { permissions(admin, project_work_item) }

          it { expect_allowed(:report_spam) }
        end

        context 'with admin on project_confidential_work_item' do
          subject { permissions(admin, project_confidential_work_item) }

          it { expect_allowed(:report_spam) }
        end
      end

      context 'when checking link and hierarchy permissions with incident work items for guest members' do
        subject { permissions(guest, incident) }

        it { expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy) }
      end

      context 'when checking link and hierarchy permissions with non-incident work items for guest members' do
        subject { permissions(guest, project_work_item) }

        it { expect_allowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy) }
      end

      context 'with a guest on a confidential work item they cannot read' do
        subject { permissions(guest, project_confidential_work_item) }

        # The Guest role grants the link permissions for the whole project, so only
        # the read check stops them on confidential work items.
        it { expect_disallowed(:read_work_item, :admin_work_item_link, :create_work_item_link, :delete_work_item_link) }
      end

      # ProjectPolicy gives these bots the Reporter level without membership, so the
      # Guest role YAML would grant the link permissions. Issue links deny them too.
      context 'with the support bot on a service desk project' do
        subject { permissions(support_bot, project_work_item) }

        before do
          allow(::ServiceDesk).to receive(:enabled?).with(private_project).and_return(true)
        end

        it 'can update the work item but cannot add or remove its links' do
          expect_allowed(:read_work_item, :update_work_item)
          expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link)
        end
      end

      context 'with the alert bot' do
        subject { permissions(Users::Internal.in_organization(private_project.organization_id).alert_bot, project_work_item) }

        it 'can update the work item but cannot add or remove its links' do
          expect_allowed(:read_work_item, :update_work_item)
          expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link)
        end
      end
    end

    context 'with public project' do
      let_it_be(:project_work_item) { create(:work_item, project: public_project, user_agent_detail: create(:user_agent_detail)) }
      let_it_be(:project_confidential_work_item) { create(:work_item, confidential: true, project: public_project, user_agent_detail: create(:user_agent_detail)) }
      let_it_be(:authored_project_work_item) { create(:work_item, project: private_project, author: guest_author) }
      let_it_be(:authored_project_confidential_work_item) { create(:work_item, confidential: true, project: private_project, author: guest_author) }
      let(:not_persisted_project_work_item) { build(:work_item, project: public_project) }

      let_it_be(:incident_work_item) { create(:work_item, :incident, project: public_project) }

      let_it_be(:support_bot) { Users::Internal.in_organization(public_project.organization_id).support_bot }

      it_behaves_like 'checks abilities for project level work items'

      context 'when checking non-member abilities' do
        context 'with non_member_user on project_work_item' do
          subject { permissions(non_member_user, project_work_item) }

          it { expect_allowed(:read_work_item, :read_issue, :read_note, :create_note) }

          it 'denies the permissions' do
            expect_disallowed(
              :admin_work_item, :update_work_item, :delete_work_item, :update_work_item_hierarchy, :admin_work_item_link, :create_work_item_link, :delete_work_item_link,
              :report_spam, :move_work_item, :clone_work_item
            )
          end

          it 'denies summarize_comments', if: Gitlab.ee? do
            expect_disallowed(:summarize_comments)
          end
        end

        context 'with non_member_user on project_confidential_work_item' do
          subject { permissions(non_member_user, project_confidential_work_item) }

          it 'denies the permissions' do
            expect_disallowed(
              :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
              :update_work_item_hierarchy, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :report_spam, :move_work_item, :clone_work_item
            )
          end

          it 'denies summarize_comments', if: Gitlab.ee? do
            expect_disallowed(:summarize_comments)
          end
        end
      end

      context 'when checking admin abilities for spam reporting', :enable_admin_mode do
        context 'with admin on project_work_item' do
          subject { permissions(admin, project_work_item) }

          it { expect_allowed(:report_spam) }
        end

        context 'with admin on project_confidential_work_item' do
          subject { permissions(admin, project_confidential_work_item) }

          it { expect_allowed(:report_spam) }
        end
      end

      context 'when checking link and hierarchy permissions with incident work items for guest members' do
        subject { permissions(guest, incident_work_item) }

        it { expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy) }
      end

      context 'when checking link and hierarchy permissions with non-incident work items for guest members' do
        subject { permissions(non_member_user, project_work_item) }

        it { expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy) }
      end
    end
  end

  context 'with group level work items' do
    context 'with private group' do
      let_it_be(:work_item) { create(:work_item, :group_level, namespace: private_group) }
      let_it_be(:confidential_work_item) { create(:work_item, :group_level, confidential: true, namespace: private_group) }
      let_it_be(:authored_work_item) { create(:work_item, :group_level, namespace: private_group, author: group_guest_author) }
      let_it_be(:authored_confidential_work_item) { create(:work_item, :group_level, confidential: true, namespace: private_group, author: group_guest_author) }
      let(:not_persisted_work_item) { build(:work_item, :group_level, namespace: private_group) }

      it_behaves_like 'abilities without group level work items license'
      it_behaves_like 'abilities with group level work items license'

      context 'with group level work items license', if: Gitlab.ee? do
        before do
          stub_licensed_features(epics: true)
        end

        # non-member abilities checks are extracted separately from shared examples because behaviour is different
        # between public and private groups when group level work items licence is enabled.
        context 'when checking non-member abilities' do
          context 'with non_member_user on work_item' do
            subject { permissions(non_member_user, work_item) }

            it 'denies the permissions' do
              expect_disallowed(
                :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
                :update_work_item_hierarchy, :set_work_item_metadata, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :move_work_item,
                :clone_work_item, :summarize_comments
              )
            end
          end

          context 'with non_member_user on confidential_work_item' do
            subject { permissions(non_member_user, confidential_work_item) }

            it 'denies the permissions' do
              expect_disallowed(
                :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
                :update_work_item_hierarchy, :set_work_item_metadata, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :move_work_item,
                :clone_work_item, :summarize_comments
              )
            end
          end
        end
      end
    end

    context 'with public group' do
      let_it_be(:work_item) { create(:work_item, :group_level, namespace: public_group) }
      let_it_be(:confidential_work_item) { create(:work_item, :group_level, confidential: true, namespace: public_group) }
      let_it_be(:authored_work_item) { create(:work_item, :group_level, namespace: public_group, author: group_guest_author) }
      let_it_be(:authored_confidential_work_item) { create(:work_item, :group_level, confidential: true, namespace: public_group, author: group_guest_author) }
      let(:not_persisted_work_item) { build(:work_item, :group_level, namespace: public_group) }

      it_behaves_like 'abilities without group level work items license'
      it_behaves_like 'abilities with group level work items license'

      context 'with group level work items license', if: Gitlab.ee? do
        before do
          stub_licensed_features(epics: true)
        end

        # non-member abilities checks are extracted separately from shared examples because behaviour is different
        # between public and private groups when group level work items licence is enabled.
        context 'when checking non-member abilities' do
          context 'with non_member_user on work_item' do
            subject { permissions(non_member_user, work_item) }

            it { expect_allowed(:read_work_item, :read_issue, :read_note, :create_note) }

            it 'denies the permissions' do
              expect_disallowed(
                :admin_work_item, :update_work_item, :delete_work_item, :update_work_item_hierarchy, :set_work_item_metadata,
                :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :move_work_item, :clone_work_item, :summarize_comments
              )
            end
          end

          context 'with non_member_user on confidential_work_item' do
            subject { permissions(non_member_user, confidential_work_item) }

            it 'denies the permissions' do
              expect_disallowed(
                :read_work_item, :read_issue, :read_note, :admin_work_item, :update_work_item, :delete_work_item,
                :update_work_item_hierarchy, :set_work_item_metadata, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :create_note, :move_work_item,
                :clone_work_item, :summarize_comments
              )
            end
          end
        end
      end
    end
  end

  # The non-member prevent on the link permissions carves out admins, who get them
  # through admin mode rather than membership.
  context 'with an admin who is not a member of the project' do
    let_it_be(:public_project_work_item) { create(:work_item, project: public_project) }

    subject { permissions(admin, public_project_work_item) }

    context 'with admin mode enabled', :enable_admin_mode do
      it { expect_allowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link) }
    end

    # The project is public, so the admin can still read the work item without admin mode.
    context 'with admin mode disabled' do
      it 'can read the work item but cannot add or remove its links' do
        expect_allowed(:read_work_item)
        expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link)
      end
    end
  end

  context 'when the namespace is read-only' do
    let_it_be(:group_owner) { create(:user) }
    let_it_be_with_reload(:pending_deletion_group) { create(:group, owners: group_owner) }
    let_it_be(:member) { create(:user, developer_of: pending_deletion_group) }
    let_it_be(:pending_deletion_project) { create(:project, group: pending_deletion_group) }
    let_it_be(:archived_project) { create(:project, :archived, developers: member) }

    before_all do
      # The service enqueues a notification mailer, which the before_all transaction rejects.
      Sidekiq::Worker.skipping_transaction_check do
        ::Groups::MarkForDeletionService.new(pending_deletion_group, group_owner).execute
      end
    end

    context 'with a work item in an archived project' do
      let(:work_item) { create(:work_item, project: archived_project) }

      subject { permissions(member, work_item) }

      it 'disallows administering and linking work items in an archived project' do
        expect_disallowed(:admin_work_item, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy)
      end
    end

    context 'with a work item in a project whose own deletion is in progress' do
      let(:work_item) { create(:work_item, project: create(:project, pending_delete: true, developers: member)) }

      subject { permissions(member, work_item) }

      # project:pending_deletion lists the link permissions but not admin_work_item_link.
      it 'keeps the work item readable but disallows linking, including admin_work_item_link' do
        expect_allowed(:read_work_item)
        expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link)
      end
    end

    context 'with a work item in a project whose group is scheduled for deletion' do
      let(:work_item) { create(:work_item, project: pending_deletion_project) }

      subject { permissions(member, work_item) }

      it 'disallows administering and linking work items in a project whose group is scheduled for deletion' do
        expect_disallowed(:admin_work_item, :admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy)
      end
    end

    context 'with a group level work item in a group scheduled for deletion', if: Gitlab.ee? do
      let(:work_item) { create(:work_item, :group_level, namespace: pending_deletion_group) }

      before do
        stub_licensed_features(epics: true)
      end

      subject { permissions(member, work_item) }

      it 'disallows linking group level work items in a group scheduled for deletion' do
        expect_disallowed(:admin_work_item_link, :create_work_item_link, :delete_work_item_link, :update_work_item_hierarchy)
      end
    end
  end
end
# rubocop:enable Layout/LineLength
