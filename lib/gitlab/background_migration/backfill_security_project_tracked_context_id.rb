# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    # Backfills security_project_tracked_context_id on vulnerability_occurrences and vulnerability_reads with the
    # project's default tracked context, creating the default context when the project has none.
    #
    # Batches over vulnerability_occurrences.id. Reads are matched through vulnerability_id and get the context of
    # their vulnerability's occurrence, including occurrences that already had a context. vulnerability_statistics and
    # vulnerability_historical_statistics are backfilled separately.
    # rubocop:disable Metrics/ClassLength -- isolated Project/Repository models to read the default branch from Gitaly
    class BackfillSecurityProjectTrackedContextId < BatchedMigrationJob
      cursor :id

      operation_name :backfill_security_project_tracked_context_id
      tables_to_check_for_vacuum :vulnerability_occurrences, :vulnerability_reads, :security_project_tracked_contexts
      feature_category :vulnerability_management

      BRANCH_CONTEXT_TYPE = 1
      TRACKED_STATE = 2
      # Findings on legacy projects use v1 (context unaware) UUIDs. Using v2 would change them on the next scan.
      CONTEXT_UNAWARE_UUID_VERSION = 1
      # Matches Project#default_branch_or_main, used by Security::ProjectTrackedContexts::FindOrCreateService.
      FALLBACK_BRANCH = 'main'
      LOGGED_IDS_LIMIT = 10
      # Every updated row is a non-HOT write, so long VALUES lists are slow on a cold cache.
      VALUES_SLICE_SIZE = 50

      TRANSIENT_GITALY_ERRORS = [::Gitlab::Git::CommandTimedOut, ::Gitlab::Git::ResourceExhaustedError].freeze
      # Code bugs re-raise too, so they fail the batch instead of showing up as skipped projects.
      CODE_ERRORS = [::NameError, ::TypeError].freeze
      # Building the project path can query the main database when the route row is missing.
      TRANSIENT_DATABASE_ERRORS = [::ActiveRecord::QueryAborted, ::ActiveRecord::ConnectionNotEstablished].freeze

      # Ingestion is creating the default context; fail the batch so the runner retries it.
      TrackedContextLockedError = Class.new(StandardError)
      # Another process changed the project's contexts while the default was being created; fail the batch so the
      # retry promotes the context that blocked the insert.
      TrackedContextConflictError = Class.new(StandardError)

      Occurrence = Struct.new(:id, :project_id, :vulnerability_id, :context_id)

      def perform
        each_sub_batch do |sub_batch|
          occurrences = sub_batch_occurrences(sub_batch)
          assigned = assign_default_contexts(occurrences.select { |occurrence| occurrence.context_id.nil? })

          backfill_occurrences(assigned)
          backfill_reads(occurrences)
        end
      end

      private

      # @note MATERIALIZED stops the planner from switching away from the primary key scan.
      def sub_batch_occurrences(sub_batch)
        cte = Gitlab::SQL::CTE.new(
          :sub_batch,
          sub_batch
            .select(:id, :project_id, :vulnerability_id, :security_project_tracked_context_id)
            .limit(sub_batch_size),
          materialized: true
        )

        VulnerabilityOccurrence
          .with(cte.to_arel)
          .from(cte.alias_to(VulnerabilityOccurrence.arel_table))
          .order(:id)
          .pluck(:id, :project_id, :vulnerability_id, :security_project_tracked_context_id)
          .map { |row| Occurrence.new(*row) }
      end

      # @note Leaves out occurrences of skipped projects, so their rows stay NULL.
      def assign_default_contexts(occurrences)
        return [] if occurrences.empty?

        project_ids = occurrences.map(&:project_id).uniq
        context_ids = default_context_ids_by_project(project_ids)
        context_ids.merge!(create_default_contexts(project_ids - context_ids.keys))

        occurrences.select do |occurrence|
          occurrence.context_id = context_ids[occurrence.project_id]
        end
      end

      def default_context_ids_by_project(project_ids)
        SecurityProjectTrackedContext
          .where(project_id: project_ids, is_default: true, context_type: BRANCH_CONTEXT_TYPE)
          .order(:id)
          .pluck(:project_id, :id)
          .group_by(&:first)
          .to_h do |project_id, rows|
            context_ids = rows.map(&:last)
            log_multiple_defaults(project_id, context_ids) if context_ids.size > 1

            [project_id, context_ids.first]
          end
      end

      def create_default_contexts(project_ids)
        return {} if project_ids.empty?

        projects_by_id = Project.where(id: project_ids).preload(:route, :namespace).index_by(&:id)

        project_ids.each_with_object({}) do |project_id, created|
          project = projects_by_id[project_id]

          unless project
            log_skip('because the project does not exist', project_id)
            next
          end

          context_id = create_default_context(project)
          created[project_id] = context_id if context_id
        end
      end

      def create_default_context(project)
        # Resolved before the lock: Gitaly calls stay out of the sec transaction.
        default_branch = default_branch_for(project)
      rescue StandardError => e # rubocop:disable BackgroundMigration/AvoidSilentRescueExceptions -- skip and log so one broken repository can't fail the migration
        raise if transient_error?(e) || CODE_ERRORS.any? { |klass| e.is_a?(klass) }

        log_skip(
          'after an error reading the default branch', project.id,
          Labkit::Fields::ERROR_TYPE => e.class.name, Labkit::Fields::ERROR_MESSAGE => e.message
        )

        nil
      else
        find_or_create_default_context(project, default_branch)
      end

      def default_branch_for(project)
        ::Gitlab::GitalyClient.allow_n_plus_1_calls { project.default_branch.presence } || FALLBACK_BRANCH
      end

      def find_or_create_default_context(project, default_branch)
        connection.transaction do
          unless obtain_lock(project.id)
            # Another process (ingestion) holds the lock. Use its default context if committed,
            # otherwise raise so the batch is retried.
            next default_context_id(project.id) ||
              raise(TrackedContextLockedError, "Tracked context lock is held for project #{project.id}")
          end

          # Re-check inside the lock in case ingestion created the default context after the first read.
          default_context_id(project.id) ||
            promote_context(project, default_branch) ||
            insert_context(project, default_branch)
        end
      end

      # @note Uses the same key as {Security::ProjectTrackedContexts::FindOrCreateService#lock_key} for default
      #   contexts, so the backfill and ingestion never create a default context for the same project at once.
      def obtain_lock(project_id)
        lock_key = connection.quote("security:project_tracked_contexts:#{project_id}:default")

        connection.select_value("SELECT pg_try_advisory_xact_lock(hashtextextended(#{lock_key}, 0))")
      end

      def default_context_id(project_id)
        SecurityProjectTrackedContext
          .where(project_id: project_id, is_default: true, context_type: BRANCH_CONTEXT_TYPE)
          .order(:id)
          .pick(:id)
      end

      def promote_context(project, default_branch)
        context_id = SecurityProjectTrackedContext
          .where(project_id: project.id, context_name: default_branch, context_type: BRANCH_CONTEXT_TYPE,
            is_default: false)
          .pick(:id)
        return unless context_id

        updated_count = SecurityProjectTrackedContext
          .where(id: context_id, is_default: false)
          .update_all(is_default: true, state: TRACKED_STATE, updated_at: Time.current)
        return unless updated_count == 1

        log_context('Promoted non-default tracked context to default', project.id, context_id, default_branch)

        context_id
      end

      def insert_context(project, default_branch)
        now = Time.current

        result = SecurityProjectTrackedContext.insert_all(
          [{
            project_id: project.id,
            context_name: default_branch,
            context_type: BRANCH_CONTEXT_TYPE,
            is_default: true,
            state: TRACKED_STATE,
            uuid_version: CONTEXT_UNAWARE_UUID_VERSION,
            traversal_ids: project.namespace.traversal_ids,
            created_at: now,
            updated_at: now
          }],
          unique_by: %i[project_id context_name context_type],
          returning: %i[id]
        )

        context_id = result.rows.first&.first
        # A conflicting row means it was created concurrently; only use it when it is the default context.
        context_id ||= default_context_id(project.id)

        unless context_id
          raise TrackedContextConflictError,
            "Non-default tracked context #{default_branch} blocks the default for project #{project.id}"
        end

        log_context('Created default tracked context', project.id, context_id, default_branch)

        context_id
      end

      def backfill_occurrences(occurrences)
        occurrences.each_slice(VALUES_SLICE_SIZE) do |slice|
          connection.execute(<<~SQL)
            UPDATE vulnerability_occurrences
            SET security_project_tracked_context_id = v.context_id
            FROM (VALUES #{values_list(slice.map { |o| [o.id, o.context_id] })}) AS v(id, context_id)
            WHERE vulnerability_occurrences.id = v.id
              AND vulnerability_occurrences.security_project_tracked_context_id IS NULL
          SQL
        end
      end

      # @note Matches reads through the unique vulnerability_reads.vulnerability_id, so reads without a
      #   vulnerability_occurrence_id and reads whose occurrence already had a context are covered too.
      def backfill_reads(occurrences)
        context_ids_by_vulnerability(occurrences).each_slice(VALUES_SLICE_SIZE) do |slice|
          connection.execute(<<~SQL)
            UPDATE vulnerability_reads
            SET security_project_tracked_context_id = v.context_id
            FROM (VALUES #{values_list(slice)}) AS v(vulnerability_id, context_id)
            WHERE vulnerability_reads.vulnerability_id = v.vulnerability_id
              AND vulnerability_reads.security_project_tracked_context_id IS NULL
          SQL
        end
      end

      # @note When a vulnerability has several occurrences in the sub-batch with different contexts, the default
      #   context wins, then the context of the lowest occurrence id.
      def context_ids_by_vulnerability(occurrences)
        candidates = occurrences
          .select { |occurrence| occurrence.vulnerability_id && occurrence.context_id }
          .group_by(&:vulnerability_id)
          .transform_values { |rows| rows.map(&:context_id).uniq }

        conflicts = candidates.select { |_, context_ids| context_ids.size > 1 }
        return candidates.transform_values(&:first) if conflicts.empty?

        default_ids = SecurityProjectTrackedContext
          .where(id: conflicts.values.flatten.uniq, is_default: true, context_type: BRANCH_CONTEXT_TYPE)
          .pluck(:id)
          .to_set

        log_conflicting_contexts(conflicts.keys)

        candidates.transform_values do |context_ids|
          context_ids.find { |context_id| default_ids.include?(context_id) } || context_ids.first
        end
      end

      def values_list(pairs)
        pairs.map { |first, second| "(#{Integer(first)}::bigint, #{Integer(second)}::bigint)" }.join(', ')
      end

      def log_conflicting_contexts(vulnerability_ids)
        ::Gitlab::BackgroundMigration::Logger.warn(
          message: 'Found vulnerabilities with occurrences in different tracked contexts',
          migration: self.class.name,
          vulnerability_ids_count: vulnerability_ids.size,
          vulnerability_ids: vulnerability_ids.first(LOGGED_IDS_LIMIT)
        )
      end

      def log_multiple_defaults(project_id, context_ids)
        ::Gitlab::BackgroundMigration::Logger.warn(
          message: 'Found multiple default tracked contexts, using the lowest id',
          migration: self.class.name,
          Labkit::Fields::GL_PROJECT_ID => project_id,
          tracked_context_ids: context_ids
        )
      end

      def log_context(message, project_id, context_id, default_branch)
        ::Gitlab::BackgroundMigration::Logger.info(
          message: message,
          migration: self.class.name,
          Labkit::Fields::GL_PROJECT_ID => project_id,
          tracked_context_id: context_id,
          default_branch: default_branch
        )
      end

      def log_skip(reason, project_id, **details)
        ::Gitlab::BackgroundMigration::Logger.warn(
          message: "Skipped tracked context backfill #{reason}",
          migration: self.class.name,
          Labkit::Fields::GL_PROJECT_ID => project_id,
          **details
        )
      end

      def transient_error?(error)
        case error
        when *TRANSIENT_GITALY_ERRORS, *TRANSIENT_DATABASE_ERRORS
          true
        when ::Gitlab::Git::CommandError
          # Gitaly maps DEADLINE_EXCEEDED to CommandTimedOut, so only UNAVAILABLE is left here.
          error.status == GRPC::Core::StatusCodes::UNAVAILABLE
        else
          false
        end
      end

      class SecurityProjectTrackedContext < ::SecApplicationRecord
        self.table_name = 'security_project_tracked_contexts'
      end

      class VulnerabilityOccurrence < ::SecApplicationRecord
        self.table_name = 'vulnerability_occurrences'
      end

      module Routable
        extend ActiveSupport::Concern

        included do
          self.store_full_class_name = false

          has_one :route, as: :source
        end

        def full_path
          route&.path || build_full_path
        end

        def build_full_path
          if parent && path
            "#{parent.full_path}/#{path}"
          else
            path
          end
        end
      end

      class Route < ::ApplicationRecord
        self.table_name = 'routes'
      end

      class Namespace < ::ApplicationRecord
        include Routable

        self.table_name = 'namespaces'
        self.inheritance_column = :_type_disabled

        belongs_to :parent,
          class_name: '::Gitlab::BackgroundMigration::BackfillSecurityProjectTrackedContextId::Namespace'
      end

      class Repository
        def initialize(full_path, container, shard:, disk_path:)
          @full_path = full_path
          @shard = shard
          @disk_path = disk_path || full_path
          @container = container
        end

        def root_ref
          raw_repository&.root_ref
        rescue ::Gitlab::Git::Repository::NoRepository
          nil
        end

        private

        attr_reader :full_path, :shard, :disk_path, :container

        def raw_repository
          return unless full_path

          @raw_repository ||= ::Gitlab::Git::Repository.new(
            shard,
            "#{disk_path}.git",
            ::Gitlab::GlRepository::PROJECT.identifier_for_container(container),
            container.full_path,
            container: container
          )
        end
      end

      module Storage
        class Hashed
          REPOSITORY_PATH_PREFIX = '@hashed'

          attr_accessor :container

          def initialize(container)
            @container = container
          end

          def disk_path
            "#{base_dir}/#{disk_hash}"
          end

          private

          def base_dir
            "#{REPOSITORY_PATH_PREFIX}/#{disk_hash[0..1]}/#{disk_hash[2..3]}"
          end

          # @note Only persisted projects are loaded, so the id is always set.
          def disk_hash
            @disk_hash ||= Digest::SHA2.hexdigest(container.id.to_s)
          end
        end

        class LegacyProject
          attr_accessor :project

          def initialize(project)
            @project = project
          end

          def disk_path
            project.full_path
          end
        end
      end

      class Project < ::ApplicationRecord
        include Routable

        self.table_name = 'projects'

        belongs_to :namespace,
          class_name: '::Gitlab::BackgroundMigration::BackfillSecurityProjectTrackedContextId::Namespace'
        alias_method :parent, :namespace

        has_one :route,
          as: :source,
          class_name: '::Gitlab::BackgroundMigration::BackfillSecurityProjectTrackedContextId::Route'

        def default_branch
          repository.root_ref
        end

        def repository
          @repository ||= Repository.new(
            full_path, self, shard: repository_storage, disk_path: storage.disk_path
          )
        end

        private

        def storage
          @storage ||=
            if storage_version.to_i >= 1
              Storage::Hashed.new(self)
            else
              Storage::LegacyProject.new(self)
            end
        end
      end
    end
    # rubocop:enable Metrics/ClassLength
  end
end
