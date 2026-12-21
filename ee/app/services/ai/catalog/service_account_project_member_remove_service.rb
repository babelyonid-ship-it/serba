# frozen_string_literal: true

module Ai
  module Catalog
    # Removes service account project memberships, keeping those an item consumer still needs.
    class ServiceAccountProjectMemberRemoveService
      MemberDeletionError = Class.new(StandardError)

      BATCH_SIZE = 1000
      # Each deleted authorization reads and writes pages no earlier batch touched, so a cold
      # 1,000-row delete runs for seconds. Smaller statements keep each one short.
      REVOKE_BATCH_SIZE = 100

      # @param memberships [ActiveRecord::Relation<ProjectMember>] service account project memberships
      # @param current_user [User, nil] passed to Members::DestroyService; nil records a system removal
      # @param destroy_options [Hash] extra Members::DestroyService options
      def initialize(memberships, current_user:, **destroy_options)
        @memberships = memberships
        @current_user = current_user
        @destroy_options = destroy_options
        @bulk_revoke_by_user_id = {}
      end

      def execute
        # One query per batch: the hierarchy worker's memberships resolve every project in the hierarchy, and
        # each_batch would run that twice per batch.
        memberships.preload(:user).find_in_batches(batch_size: BATCH_SIZE) { |batch| remove_batch(batch) } # rubocop:disable CodeReuse/ActiveRecord -- avoids loading the user once per membership

        ServiceResponse.success
      end

      private

      attr_reader :memberships, :current_user, :destroy_options

      def remove_batch(members)
        members.each_slice(REVOKE_BATCH_SIZE) { |slice| remove_slice(slice) }
      end

      # @param members [Array<ProjectMember>] at most REVOKE_BATCH_SIZE
      # @return [void]
      # @note Checks the whole slice before deleting. A sync that configures a project after this check gets its
      #   membership back from {#reconcile}.
      def remove_slice(members)
        members.group_by(&:user_id).each do |user_id, user_members|
          needed = ItemConsumer.project_ids_needing_service_account(user_id, user_members.map(&:source_id))
          user_members.each { |member| remove(member) unless needed.include?(member.source_id) }
        end
      ensure
        reconcile(members.select(&:destroyed?))
      end

      # @param members [Array<ProjectMember>] memberships this service just deleted
      # @return [void]
      # @note A sync can configure a project again after its membership was checked here. Those memberships are added
      #   back and keep their authorizations. Every service account is revoked before any is added back, so a lock
      #   failure while adding back can't skip a revoke. Runs after commit, as the bulk add can't run in a transaction.
      def reconcile(members)
        ActiveRecord.after_all_transactions_commit do
          to_restore_by_user = members.group_by(&:user).to_h do |user, user_members|
            project_ids = ItemConsumer.project_ids_needing_service_account(user.id, user_members.map(&:source_id))
            to_restore, to_revoke = user_members.partition { |member| project_ids.include?(member.source_id) }

            revoke_project_authorizations(to_revoke)
            [user, to_restore]
          end

          to_restore_by_user.each { |user, to_restore| restore(user, to_restore) }
        end

        nil
      end

      # @param user [User] the service account
      # @param members [Array<ProjectMember>] deleted memberships of the user that are needed again
      # @return [void]
      # @note Added as the system, because current_user removed the memberships, and whoever configured the projects
      #   again isn't known here.
      def restore(user, members)
        return if members.empty?

        projects = ::Project.id_in(members.map(&:source_id))
        memberships = projects.map { |project| { project: project, service_account: user } }

        ::Ai::ServiceAccountProjectMemberBulkAddService
          .new(memberships, current_user: nil, wait_for_expiry: true)
          .execute
        nil
      end

      def remove(member)
        ::Members::DestroyService.new(
          member,
          current_user: current_user,
          skip_authorized_projects_refresh: bulk_revoke?(member.user),
          **destroy_options
        ).execute

        return if member.destroyed?

        error = "Could not delete member: #{member.errors.full_messages.to_sentence}"

        ::Gitlab::ErrorTracking.track_and_raise_for_dev_exception(
          MemberDeletionError.new(error), { project_id: member.source_id, service_account_id: member.user_id }
        )
      end

      # @note Only when the user has no group memberships, so their access to these projects comes from the
      #   project memberships alone and deleting the authorizations can't remove access a group grants.
      def bulk_revoke?(user)
        @bulk_revoke_by_user_id.fetch(user.id) do
          @bulk_revoke_by_user_id[user.id] = !user.group_members.exists?
        end
      end

      # @note Called after commit from {#reconcile}, with at most REVOKE_BATCH_SIZE members. Writes under the user's
      #   lock like the other synchronous refreshes. The members delete trigger queued the same refresh, so a lock
      #   timeout is logged rather than failing the removal.
      def revoke_project_authorizations(members)
        members.select { |member| bulk_revoke?(member.user) }.group_by(&:user_id).each do |user_id, user_members|
          revoke_logging_lock_timeout(user_id, user_members.map(&:source_id))
        end
      end

      def revoke_logging_lock_timeout(user_id, project_ids)
        ::Authz::ProjectAuthorizations::WriteBatchService.new(user_id: user_id).execute(project_ids) do |ids|
          ::ApplicationRecord.uncached do
            ::Authz::UserProjectGrants.new(user_id, cached: false).max_access_levels(ids)
          end
        end
      rescue ActiveRecord::LockWaitTimeout => e
        Gitlab::AppJsonLogger.warn(
          event: 'project_authorizations_refresh_lock_timeout',
          Labkit::Fields::GL_USER_ID.to_sym => user_id,
          'project_refresh.service': self.class.name,
          Labkit::Fields::ERROR_MESSAGE.to_sym => e.message
        )
      end
    end
  end
end
