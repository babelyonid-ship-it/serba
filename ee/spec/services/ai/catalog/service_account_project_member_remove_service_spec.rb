# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::ServiceAccountProjectMemberRemoveService, feature_category: :ai_catalog_curation do
  include ExclusiveLeaseHelpers

  let_it_be(:current_user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: group) }
  let_it_be(:needed_project) { create(:project, group: group) }
  let_it_be(:project_consumer) { create(:ai_catalog_item_consumer, :child_item_consumer, project: needed_project) }
  let_it_be(:service_account) { project_consumer.parent_item_consumer.service_account }

  let(:memberships) do
    ProjectMember.in_projects([project.id, other_project.id, needed_project.id]).with_user(service_account)
  end

  subject(:execute) do
    described_class.new(memberships, current_user: current_user, skip_authorization: true).execute
  end

  before_all do
    [project, other_project, needed_project].each { |p| p.add_developer(service_account) }
  end

  def authorized_project_ids
    ProjectAuthorization.where(user: service_account).pluck(:project_id)
  end

  describe '#execute' do
    it 'removes memberships that are no longer needed and keeps the needed ones', :aggregate_failures do
      expect(execute).to be_success

      expect(project.member(service_account)).to be_nil
      expect(other_project.member(service_account)).to be_nil
      expect(needed_project.member(service_account)).to be_present
    end

    it 'passes the options to Members::DestroyService, skipping the per-membership refresh' do
      expect(Members::DestroyService).to receive(:new)
        .with(
          an_instance_of(ProjectMember),
          current_user: current_user, skip_authorization: true, skip_authorized_projects_refresh: true
        )
        .twice.and_call_original

      execute
    end

    it 'revokes access to the projects of the removed memberships only' do
      execute

      expect(authorized_project_ids).to contain_exactly(needed_project.id)
    end

    it 'queries the memberships once per batch' do
      stub_const("#{described_class}::BATCH_SIZE", 1)

      recorder = ActiveRecord::QueryRecorder.new { execute }
      membership_queries = recorder.log.grep(/"members"."source_id" IN \([\d, ]+\) AND "members"."user_id" = /)

      # One query for each of the three memberships, then one that finds no more.
      expect(membership_queries.size).to eq(4)
    end

    it "revokes access once per batch, under the service account's lock" do
      stub_const("#{described_class}::BATCH_SIZE", 1)

      expect(Authz::ProjectAuthorizations::WriteBatchService).to receive(:new)
        .with(user_id: service_account.id).twice.and_call_original

      execute
    end

    it 'checks each slice with one batched query, before and after removing', :aggregate_failures do
      expect(Ai::Catalog::ItemConsumer).to receive(:project_ids_needing_service_account)
        .with(service_account.id, contain_exactly(project.id, other_project.id, needed_project.id))
        .and_call_original
      expect(Ai::Catalog::ItemConsumer).to receive(:project_ids_needing_service_account)
        .with(service_account.id, contain_exactly(project.id, other_project.id))
        .and_call_original

      execute
    end

    it 'revokes access in slices within a batch', :aggregate_failures do
      stub_const("#{described_class}::REVOKE_BATCH_SIZE", 1)

      expect(Authz::ProjectAuthorizations::WriteBatchService).to receive(:new)
        .with(user_id: service_account.id).twice.and_call_original

      execute

      expect(authorized_project_ids).to contain_exactly(needed_project.id)
    end

    context 'when a sync configures a project while its membership is removed' do
      let(:parent_consumer) { project_consumer.parent_item_consumer }

      def configure(project_to_configure)
        create(:ai_catalog_item_consumer, project: project_to_configure, parent_item_consumer: parent_consumer,
          item: parent_consumer.item)
      end

      def after_the_first_slice_is_checked
        checked = false
        allow(Ai::Catalog::ItemConsumer).to receive(:project_ids_needing_service_account)
          .and_wrap_original do |m, *args|
            m.call(*args).tap do
              yield unless checked
              checked = true
            end
          end
      end

      def before_removing(removed_project)
        allow(Members::DestroyService).to receive(:new).and_wrap_original do |m, member, **kwargs|
          yield if member.source_id == removed_project.id
          m.call(member, **kwargs)
        end
      end

      it 'adds back a membership configured after it was checked', :aggregate_failures do
        # The sync's bulk add sees the membership still there, so only the configuration is saved.
        after_the_first_slice_is_checked { configure(project) }

        execute

        expect(project.member(service_account)).to be_present
        expect(project.member(service_account).created_by).to be_nil
        expect(other_project.member(service_account)).to be_nil
        expect(authorized_project_ids).to contain_exactly(project.id, needed_project.id)
      end

      it 'keeps the authorization of a membership a sync adds back', :aggregate_failures do
        before_removing(other_project) do
          configure(project)
          Ai::ServiceAccountProjectMemberBulkAddService.new([{ project: project, service_account: service_account }])
            .execute
        end

        execute

        expect(project.member(service_account)).to be_present
        expect(authorized_project_ids).to contain_exactly(project.id, needed_project.id)
      end

      context 'when another job holds the bulk add lock for the service account' do
        before do
          # Shortens the polls, so the wait for the lock doesn't sleep for its whole expiry.
          stub_const('Ai::ServiceAccountProjectMemberBulkAddService::BACKGROUND_LOCK_SLEEP', 0.001.seconds)
          stub_exclusive_lease_taken(
            "ai:service_account_project_member_bulk_add:#{service_account.id}", timeout: 1.minute
          )
          after_the_first_slice_is_checked { configure(project) }
        end

        it 'revokes the rest, then raises without adding the membership back', :aggregate_failures do
          expect { execute }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

          expect(project.member(service_account)).to be_nil
          expect(authorized_project_ids).to contain_exactly(project.id, needed_project.id)
        end

        context 'with another service account in the same slice' do
          let_it_be(:other_service_account) { create(:service_account, provisioned_by_group: group) }

          let(:memberships) do
            ProjectMember.in_projects([project.id, other_project.id, needed_project.id])
              .with_user([service_account, other_service_account])
          end

          before_all do
            other_project.add_developer(other_service_account)
          end

          it "still revokes the other service account's access", :aggregate_failures do
            expect { execute }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

            expect(other_project.member(other_service_account)).to be_nil
            expect(ProjectAuthorization.where(user: other_service_account)).to be_empty
          end
        end
      end
    end

    context 'when every membership is still needed' do
      let(:memberships) { ProjectMember.in_projects(needed_project.id).with_user(service_account) }

      it 'adds nothing back' do
        expect(Ai::ServiceAccountProjectMemberBulkAddService).not_to receive(:new)

        execute
      end
    end

    context 'when the service account has a group membership' do
      before_all do
        create(:group).add_guest(service_account)
      end

      it 'keeps the per-membership refresh', :aggregate_failures do
        expect(Members::DestroyService).to receive(:new)
          .with(an_instance_of(ProjectMember), hash_including(skip_authorized_projects_refresh: false))
          .twice.and_call_original

        execute

        expect(authorized_project_ids).to contain_exactly(needed_project.id)
      end
    end

    context 'when removing a membership raises part way through a batch' do
      before do
        calls = 0

        allow(Members::DestroyService).to receive(:new).and_wrap_original do |original, *args, **kwargs|
          calls += 1
          raise StandardError, 'boom' if calls == 2

          original.call(*args, **kwargs)
        end
      end

      it 'still revokes access for the memberships already removed', :aggregate_failures do
        expect { execute }.to raise_error(StandardError, 'boom')

        expect(project.member(service_account)).to be_nil
        expect(authorized_project_ids).to contain_exactly(other_project.id, needed_project.id)
      end
    end

    context 'when revoking the project authorizations hits a lock timeout' do
      before do
        allow_next_instance_of(Authz::ProjectAuthorizations::WriteBatchService) do |service|
          allow(service).to receive(:execute).and_raise(ActiveRecord::LockWaitTimeout, 'lock timeout')
        end
      end

      it 'logs it instead of failing the removal', :aggregate_failures do
        allow(Gitlab::AppJsonLogger).to receive(:warn).and_call_original

        expect { execute }.not_to raise_error

        expect(project.member(service_account)).to be_nil
        expect(Gitlab::AppJsonLogger).to have_received(:warn).with(hash_including(
          event: 'project_authorizations_refresh_lock_timeout',
          Labkit::Fields::GL_USER_ID.to_sym => service_account.id
        ))
      end
    end

    context 'when called inside a transaction' do
      it 'revokes access once the transaction commits', :aggregate_failures do
        ApplicationRecord.transaction do
          execute

          expect(authorized_project_ids).to include(project.id)
        end

        expect(authorized_project_ids).to contain_exactly(needed_project.id)
      end
    end

    context 'when memberships cannot be removed' do
      before do
        allow_next_instance_of(Members::DestroyService) do |instance|
          allow(instance).to receive(:execute) do
            instance.send(:member).errors.add(:base, 'Deletion failed')
          end
        end
      end

      it 'tracks the errors and keeps access to those projects', :aggregate_failures do
        [project, other_project].each do |p|
          expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).with(
            described_class::MemberDeletionError.new('Could not delete member: Deletion failed'),
            { project_id: p.id, service_account_id: service_account.id }
          )
        end

        execute

        expect(authorized_project_ids).to contain_exactly(project.id, other_project.id, needed_project.id)
      end
    end
  end
end
