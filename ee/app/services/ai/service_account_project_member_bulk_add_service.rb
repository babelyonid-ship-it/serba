# frozen_string_literal: true

module Ai
  # Adds service accounts to projects as Developers with bulk inserts, so member callbacks,
  # validations and audit events are skipped. Existing memberships are skipped at any level. A lower authorization
  # inherited from a group is raised to Developer.
  # Takes an exclusive lease per service account, so it cannot be called inside a transaction. Only background jobs
  # pass `wait_for_expiry`, which waits until any holder's lease would have expired.
  class ServiceAccountProjectMemberBulkAddService
    include Gitlab::ExclusiveLeaseHelpers

    # Each batch holds one lock per project until it commits, so keep batches small.
    BATCH_SIZE = 100
    LOCK_TTL = 1.minute
    # Short polls let a waiter in a web request get the lock between a hierarchy worker's batches.
    LOCK_RETRIES = 50
    LOCK_SLEEP = 0.05.seconds
    # Longer polls than web callers, so a web request still gets the lock first. Long enough that the waits add up to
    # LOCK_TTL within SleepingLock::MAX_ATTEMPTS.
    BACKGROUND_LOCK_SLEEP = 1.second

    def initialize(memberships, current_user: nil, wait_for_expiry: false)
      @memberships = memberships.uniq { |membership| membership_key(membership) }
      @current_user = current_user
      @wait_for_expiry = wait_for_expiry
      @now = Time.current
      @project_ids_to_recalculate_by_user_id = Hash.new { |hash, user_id| hash[user_id] = [] }
    end

    def execute
      memberships_by_service_account = memberships.group_by { |membership| membership[:service_account].id }

      added = memberships_by_service_account.flat_map do |service_account_id, account_memberships|
        account_memberships.each_slice(BATCH_SIZE).flat_map do |batch|
          # Checked without the lock first, so a batch with nothing to add takes none. Rechecked under the lock.
          missing = reject_existing(batch)
          next [] if missing.empty?

          # members has no unique index on (source, user), so serialize check-and-insert per account.
          with_lock(service_account_id) { add_missing_members(missing) }
        end
      end

      ServiceResponse.success(payload: { added: added })
    ensure
      # A later batch can fail to get the lock after earlier batches committed. A retry skips their members.
      recalculate_authorizations
    end

    private

    attr_reader :memberships, :current_user, :wait_for_expiry, :now, :project_ids_to_recalculate_by_user_id

    def add_missing_members(batch)
      ApplicationRecord.transaction do
        # The lease only excludes this service; members added through Members::CreatorService take these locks.
        lock_projects(batch)

        memberships_to_add = reject_existing(batch)

        insert_members(memberships_to_add)
        memberships_to_add
      end
    end

    def lock_projects(batch)
      batch.map { |membership| membership[:project] }.uniq.sort_by(&:id).each do |project|
        Member.lock_source(project) if Feature.enabled?(:lock_member_creation, project)
      end
    end

    # @param batch [Array<Hash>] at most BATCH_SIZE memberships of one service account
    # @return [Array<Hash>] the memberships that don't exist yet
    def reject_existing(batch)
      existing_keys = existing_membership_keys(batch)
      batch.reject { |membership| existing_keys.include?(membership_key(membership)) }
    end

    def existing_membership_keys(batch)
      project_ids = batch.map { |membership| membership[:project].id }.uniq
      service_account_ids = batch.map { |membership| membership[:service_account].id }.uniq

      # Read from the primary so a lagging replica cannot hide members another job just inserted.
      ::Gitlab::Database::LoadBalancing::SessionMap.current(ProjectMember.load_balancer).use_primary do
        ProjectMember
          .in_projects(project_ids)
          .for_users(service_account_ids)
          .pluck(:source_id, :user_id) # rubocop:disable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit -- bounded by BATCH_SIZE pairs
          .to_set
      end
    end

    def insert_members(memberships_to_add)
      return if memberships_to_add.empty?

      ProjectMember.insert_all(memberships_to_add.map { |membership| member_attributes(membership) })
      insert_authorizations(memberships_to_add)
    end

    # @note The member insert queues a refresh event, which can be dropped until the queue replaces the projects
    #   Sidekiq refresh, so new rows are inserted here. A flow needs Developer as soon as the add returns, so the
    #   rows the queue writes later, and the inherited rows the insert skips, are recalculated after the add.
    def insert_authorizations(memberships)
      unless ::Authz::ProjectAuthorizations::RefreshEvent.replaces_sidekiq?(:projects)
        inserted_keys = ProjectAuthorization
          .insert_all(memberships.map { |membership| authorization_attributes(membership) })
          .to_set { |row| row.values_at('project_id', 'user_id') }

        memberships = memberships.reject { |membership| inserted_keys.include?(membership_key(membership)) }
      end

      memberships.each do |membership|
        project_ids_to_recalculate_by_user_id[membership[:service_account].id] << membership[:project].id
      end
    end

    # @note The member insert queued the same refresh, so a lock timeout is logged rather than failing the add.
    def recalculate_authorizations
      project_ids_to_recalculate_by_user_id.each do |user_id, project_ids|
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

    def member_attributes(membership)
      {
        source_id: membership[:project].id,
        source_type: 'Project',
        user_id: membership[:service_account].id,
        access_level: Member::DEVELOPER,
        notification_level: NotificationSetting.levels[:global],
        created_at: now,
        updated_at: now,
        created_by_id: current_user&.id,
        state: Member::STATE_ACTIVE,
        member_namespace_id: membership[:project].project_namespace_id,
        type: 'ProjectMember'
      }
    end

    def authorization_attributes(membership)
      {
        user_id: membership[:service_account].id,
        project_id: membership[:project].id,
        access_level: Member::DEVELOPER,
        is_unique: true
      }
    end

    def membership_key(membership)
      [membership[:project].id, membership[:service_account].id]
    end

    # @param service_account_id [Integer]
    # @return [Object] the block's result
    # @raise [Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError] if another holder keeps the lock
    def with_lock(service_account_id, &)
      retries, sleep_sec =
        if wait_for_expiry
          # Float division, as dividing whole-second durations floors before the ceil.
          [(LOCK_TTL.to_f / BACKGROUND_LOCK_SLEEP).ceil, BACKGROUND_LOCK_SLEEP]
        else
          [LOCK_RETRIES, LOCK_SLEEP]
        end

      in_lock(lock_key(service_account_id), ttl: LOCK_TTL, retries: retries, sleep_sec: sleep_sec, &)
    end

    def lock_key(service_account_id)
      "ai:service_account_project_member_bulk_add:#{service_account_id}"
    end
  end
end
