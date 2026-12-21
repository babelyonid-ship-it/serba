# frozen_string_literal: true

module Geo
  module Tools
    module Resolutions
      # Repairs object pool chains on a Geo secondary (gitlab-org/gitlab#639061).
      #
      # Removing a fork relationship disconnects the repository from its pool on the primary
      # only, so the secondary copy keeps borrowing from the old pool. When that project later
      # gets a pool of its own, the secondary builds it from the still-linked copy, and the new
      # pool borrows from the old one. Once a chain is deeper than the alternates Git follows,
      # every sync of the repositories below it fails with "nesting too deep".
      #
      # Only the chains under failing repositories are repaired. Shallower chains still sync,
      # and finding them would take a Gitaly call for every pool on the site. Detection is
      # failed project repository registries whose failure matches the pattern, so the daily
      # cleanup_check makes no Gitaly calls. For each failing repository the repair follows the
      # alternates up from the pool it borrows from and from the pool Rails has for it, then:
      #
      # 1. Disconnects the chained pools, oldest first. DisconnectGitAlternates only copies
      #    objects from the direct alternate, so a pool is ready only once the pool it borrows
      #    from has no alternates itself. Gitaly runs a connectivity check after each disconnect
      #    and restores the alternates file if anything is missing.
      # 2. Points each failing repository that borrows from the wrong pool at the pool Rails has
      #    for it. The repository is disconnected first: LinkRepositoryToObjectPool overwrites
      #    the alternates file without copying objects, so linking alone would cut it off from
      #    objects it needs. A failing repository with no pool in Rails is only disconnected,
      #    as on the primary.
      # 3. Resyncs the failed registries.
      #
      # A chain can end at a repository with no PoolRepository row, for example an old pool whose
      # row was deleted. When that repository borrows from nothing, the pools below it are
      # disconnected as usual. Otherwise the chain is left alone and the summary names it.
      #
      # Gitaly calls only. No database writes besides the resync, and nothing on the primary.
      class RepairObjectPoolChains < Base
        MAX_PASSES = 50
        MAX_CHAIN_DEPTH = 100

        Plan = Struct.new(:passes, :relinks, :skipped, keyword_init: true)
        # Paths are keyed as [storage, relative path]: pools on different shards can share a disk path.
        Chains = Struct.new(:pools_by_id, :pools_by_path, :unknown_paths, :links, :projects, :linked_paths,
          :skipped, keyword_init: true)

        def initialize(error_type, **options)
          super

          @failed_pool_ids = []
          @failed_project_ids = []
          @unlinked_project_ids = []
          @blocked_pool_ids = []
          @blocking_paths = []
          @still_chained_pool_ids = []
          @skipped = []
          @limit_reached = false
          @pool_limit_reached = false
        end

        def affected_count
          return 0 if pattern.blank?

          count = 0
          registry_class.each_batch(of: BATCH_SIZE) { |batch| count += matching(batch).count }
          count
        end

        # @note Reads alternates through Gitaly. Returns the whole plan, not limit lines,
        #   because an operator approves the repair from it.
        def sample(...)
          plan = build_plan
          lines = plan.passes.each_with_index.map do |pool_ids, pass|
            "Pass #{pass + 1}: disconnect pools #{pool_ids.join(', ')} from the pool they borrow from"
          end
          lines += plan.relinks.map do |project, linked_pool_id, action|
            if action == :disconnect
              "Project #{project.id}: disconnect from pool #{linked_pool_id || 'unknown'}"
            elsif action == :pool_missing
              "Project #{project.id}: disconnect from pool #{linked_pool_id || 'unknown'}; its pool " \
                "#{project.pool_repository_id} is missing on this site, so it will hold all its objects"
            else
              "Project #{project.id}: relink from pool #{linked_pool_id || 'unknown'} " \
                "to pool #{project.pool_repository_id}"
            end
          end
          lines + plan.skipped
        end

        def apply(limit: nil)
          registry_ids = failed_registry_ids
          chains = read_chains(registry_ids)
          @skipped = chains.skipped.uniq
          @skipped.each { |note| log('Object pool chain repair note', note: note) }
          disconnected = disconnect_pools(chains, limit: limit)
          relinked = relink_members(chains, limit: limit && (limit - disconnected))
          blocked = blocked_by_unknown_paths(chains)
          @blocked_pool_ids = blocked.keys
          @blocking_paths = blocked.values.map(&:last).uniq
          @still_chained_pool_ids = chains.links.keys - @failed_pool_ids - @blocked_pool_ids

          changed = disconnected + relinked
          # A limited run leaves the registries failed, so the next run can still find what is left.
          resync(registry_ids) if changed > 0 && !@limit_reached

          changed
        end

        def dry_run_message(count_label)
          "Dry run: #{count_label} repositories fail with this error. The sample lists the pools " \
            "and repositories the repair would change. Disconnecting a pool copies the objects it " \
            "borrows into that pool, so expect extra disk use on the secondary. " \
            "Re-run with DRY_RUN=false to resolve."
        end

        def summary(count)
          message = if count > 0 && @limit_reached
                      "Disconnected or relinked #{count} pools and repositories. LIMIT was reached, so the " \
                        "failed registries stay failed until a run finishes the repair."
                    elsif count > 0
                      "Disconnected or relinked #{count} pools and repositories, and reset the failed " \
                        "registries to pending for resync."
                    else
                      "Nothing was changed, so the failed registries were not resynced."
                    end

          message += " Could not disconnect pools #{@failed_pool_ids.join(', ')}." if @failed_pool_ids.present?
          message += " Could not relink projects #{@failed_project_ids.join(', ')}." if @failed_project_ids.present?

          if @unlinked_project_ids.present?
            message += " Projects #{@unlinked_project_ids.join(', ')} were disconnected but their pool is " \
              "missing on this site, so they now hold all their objects."
          end

          message += still_chained_message if @still_chained_pool_ids.present?

          if @blocked_pool_ids.present?
            message += " Pools #{@blocked_pool_ids.join(', ')} are on a chain that ends at " \
              "#{@blocking_paths.join(', ')}, which is not a known pool and borrows from another " \
              "repository. Re-running the task will not repair them."
          end

          message += " Notes: #{@skipped.join('; ')}." if @skipped.present?
          message
        end

        private

        def still_chained_message
          pools = @still_chained_pool_ids.join(', ')
          if @pool_limit_reached
            return " Pools #{pools} still borrow from another pool because LIMIT was reached. " \
              "Re-run the task to continue."
          end

          " Pools #{pools} still borrow from another pool, so the repositories below them will fail again. " \
            "See the Geo log for the errors and re-run the task."
        end

        def pattern
          error_type.match_pattern
        end

        def registry_class
          ::Geo::ProjectRepositoryRegistry
        end

        def matching(relation)
          relation.with_sync_failure_matching(pattern)
        end

        def failed_registry_ids
          return [] if pattern.blank?

          ids = []
          registry_class.each_batch(of: BATCH_SIZE) do |batch|
            ids.concat(matching(batch).pluck(registry_class.primary_key)) # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- bounded by each_batch
          end
          ids
        end

        # @note Follows only the pools on a chain above a failing repository.
        def read_chains(registry_ids)
          chains = Chains.new(pools_by_id: {}, pools_by_path: {}, unknown_paths: {}, links: {}, projects: [],
            linked_paths: {}, skipped: [])

          registry_ids.each_slice(BATCH_SIZE) do |ids|
            project_ids = registry_class.where(registry_class.primary_key => ids).pluck(:project_id) # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- at most BATCH_SIZE ids per slice
            Project.id_in(project_ids).includes(pool_repository: :shard).find_each do |project|
              read_project(chains, project)
            end
          end

          chains
        end

        def read_project(chains, project)
          linked = linked_path(project.repository.raw)
          linked &&= [project.repository_storage, linked]
          chains.projects << project
          chains.linked_paths[project.id] = linked
          follow_chain(chains, linked) if linked
          pool = project.pool_repository
          follow_chain(chains, [pool.shard_name, "#{pool.disk_path}.git"]) if pool
        rescue Gitlab::Git::BaseError, GRPC::BadStatus => e
          chains.skipped << "Project #{project.id} could not be read (#{e.class}); left alone"
        end

        def follow_chain(chains, location)
          MAX_CHAIN_DEPTH.times do
            return if chains.pools_by_path.key?(location) || chains.unknown_paths.key?(location)

            storage, path = location
            pool = PoolRepository.includes(:shard).by_disk_path_and_shard_name(path.delete_suffix('.git'), storage).take
            return read_unknown_path(chains, location) unless pool

            chains.pools_by_id[pool.id] = pool
            chains.pools_by_path[location] = pool

            path = linked_path(pool.object_pool.repository)
            return unless path

            location = [pool.shard_name, path]
            chains.links[pool.id] = location
          end
        rescue Gitlab::Git::Repository::NoRepository
          # A pool that is missing on this site: its members are disconnected by relink_member.
          chains.pools_by_path.delete(location)
          chains.unknown_paths[location] = :missing
          chains.skipped << "#{location.last} is missing on this site"
        rescue Gitlab::Git::BaseError, GRPC::BadStatus => e
          # A pool that cannot be read blocks its chain for this run only; the error may be temporary.
          chains.pools_by_path.delete(location)
          chains.unknown_paths[location] = :unreadable
          chains.skipped << "#{location.last} could not be read (#{e.class}); left alone"
        end

        # @note Records in unknown_paths whether a repository that is not a known pool borrows from
        #   nothing (true), so the pools linked to it can be disconnected, borrows from another
        #   repository (false), or could not be read (:unreadable). follow_chain records a known pool
        #   that is missing on disk as :missing.
        def read_unknown_path(chains, location)
          storage, path = location
          raw = Gitlab::Git::Repository.new(storage, path, '', nil)
          leaf = raw.exists? && linked_path(raw).nil?
          chains.unknown_paths[location] = leaf
          chains.skipped << if leaf
                              "#{path} is not a known pool and borrows from nothing; pools linked to it can be repaired"
                            else
                              "#{path} is not a known pool and borrows from another repository; left alone"
                            end
        rescue Gitlab::Git::BaseError, GRPC::BadStatus
          chains.unknown_paths[location] = :unreadable
          chains.skipped << "#{path} is not a known pool and could not be read; left alone"
        end

        def free_target?(chains, links, location)
          target = chains.pools_by_path[location]
          return !links.key?(target.id) if target

          chains.unknown_paths[location] == true
        end

        # @note A repository that is not a known pool and borrows from another one blocks every pool
        #   chained to it. Maps each blocked pool id to that repository's path.
        def blocked_by_unknown_paths(chains)
          chains.links.each_with_object({}) do |(id, path), blocked|
            MAX_CHAIN_DEPTH.times do
              target = chains.pools_by_path[path]
              break unless target && chains.links.key?(target.id)

              path = chains.links[target.id]
            end

            blocked[id] = path if chains.unknown_paths[path] == false
          end
        end

        def build_plan
          chains = read_chains(failed_registry_ids)
          links = chains.links.dup
          passes = []

          MAX_PASSES.times do
            ready = ready_pools(chains, links, failed: {})
            break if ready.empty?

            passes << ready
            ready.each { |id| links.delete(id) }
          end

          Plan.new(passes: passes, relinks: members_to_relink(chains, links), skipped: chains.skipped.uniq)
        end

        def ready_pools(chains, links, failed:)
          links.keys.select { |id| !failed[id] && free_target?(chains, links, links[id]) }
        end

        def disconnect_pools(chains, limit:)
          failed = {}
          disconnected = 0

          MAX_PASSES.times do
            ready = ready_pools(chains, chains.links, failed: failed)
            ready = ready.first(limit - disconnected) if limit
            break if ready.empty?

            ready.each do |id|
              repository = chains.pools_by_id[id].object_pool.repository
              repository.disconnect_alternates

              if linked_path(repository).nil?
                chains.links.delete(id)
                disconnected += 1
                log('Disconnected object pool from its alternate', pool_repository_id: id)
              else
                failed[id] = true
                @failed_pool_ids << id
                log('Object pool still has alternates after disconnect', pool_repository_id: id)
              end
            rescue Gitlab::Git::BaseError, GRPC::BadStatus => e
              failed[id] = true
              @failed_pool_ids << id
              log('Failed to disconnect object pool',
                pool_repository_id: id, ::Labkit::Fields::ERROR_MESSAGE => e.message)
            end

            break if limit && disconnected >= limit
          end

          if limit && disconnected >= limit && ready_pools(chains, chains.links, failed: failed).any?
            @limit_reached = true
            # Kept apart from @limit_reached, so pools stuck behind a failed disconnect are not blamed on LIMIT.
            @pool_limit_reached = true
          end

          disconnected
        end

        # @note :relink for a repository linked to a pool other than its own, :disconnect when Rails has
        #   no pool for it, :pool_missing when its own pool is missing on this site (relink_member then
        #   only disconnects it). A repository linked to a pool that is still chained waits for a later run, as
        #   disconnecting it would copy from an incomplete pool.
        def members_to_relink(chains, links)
          chains.projects.filter_map do |project|
            linked = chains.linked_paths[project.id]
            next unless linked && free_target?(chains, links, linked)

            linked_pool_id = chains.pools_by_path[linked]&.id
            pool = project.pool_repository
            next [project, linked_pool_id, :disconnect] unless pool
            next if links.key?(pool.id)
            next if pool.shard_name != project.repository.shard

            own_location = [pool.shard_name, "#{pool.disk_path}.git"]
            next if linked == own_location

            if chains.unknown_paths.key?(own_location)
              next unless chains.unknown_paths[own_location] == :missing

              next [project, linked_pool_id, :pool_missing]
            end

            [project, linked_pool_id, :relink]
          end
        end

        def relink_members(chains, limit:)
          relinked = 0
          members = members_to_relink(chains, chains.links)
          if limit && members.size > [limit, 0].max
            @limit_reached = true
            members = members.first([limit, 0].max)
          end

          members.each do |project, _linked_pool_id, action|
            changed = action == :disconnect ? disconnect_member(project) : relink_member(project)
            relinked += 1 if changed
          rescue Gitlab::Git::BaseError, GRPC::BadStatus => e
            @failed_project_ids << project.id
            log('Failed to relink repository',
              ::Labkit::Fields::GL_PROJECT_ID => project.id, ::Labkit::Fields::ERROR_MESSAGE => e.message)
          end

          relinked
        end

        def disconnect_member(project)
          raw = project.repository.raw
          raw.disconnect_alternates

          if linked_path(raw)
            @failed_project_ids << project.id
            log('Repository still has alternates after disconnect', ::Labkit::Fields::GL_PROJECT_ID => project.id)
            return false
          end

          log('Disconnected repository that has no object pool', ::Labkit::Fields::GL_PROJECT_ID => project.id)
          true
        end

        def relink_member(project)
          pool = project.pool_repository
          project.repository.raw.disconnect_alternates

          unless pool.object_pool.exists?
            @unlinked_project_ids << project.id
            log('Disconnected repository, its object pool is missing on this site',
              ::Labkit::Fields::GL_PROJECT_ID => project.id, pool_repository_id: pool.id)
            return true
          end

          pool.link_repository(project.repository)
          log('Relinked repository to its object pool',
            ::Labkit::Fields::GL_PROJECT_ID => project.id, pool_repository_id: pool.id)
          true
        end

        def resync(registry_ids)
          registry_ids.each_slice(BATCH_SIZE) do |ids|
            Geo::BulkRegistryResyncService.new(registry_class.name, ids: ids).async_execute # rubocop:disable CodeReuse/ServiceClass -- same as Resync
          end
        end

        def linked_path(raw_repository)
          raw_repository.object_pool&.repository&.relative_path
        end
      end
    end
  end
end
