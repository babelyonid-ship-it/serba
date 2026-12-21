# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    class SchedulerService < BaseService
      include Gitlab::Utils::StrongMemoize
      include Gitlab::InternalEventsTracking

      # Auto Remediation is only supported for a limited set of package managers.
      SUPPORTED_PACKAGE_MANAGERS = Eligibility::SUPPORTED_PACKAGE_MANAGERS

      # These MUST stay sorted, so that we don't have to sort using Postgres.
      # Doing so is expensive, and we cannot add another index on the sbom_occurrences
      # table.
      SORTED_SEVERITY_LEVELS = %i[critical high medium low].freeze

      RUN_RATE_LIMIT_KEY = :dependency_management_scheduler_run
      RESCHEDULE_RATE_LIMIT_KEY = :dependency_management_scheduler_reschedule

      ATTEMPTED_OCCURRENCES_KEY_PREFIX = 'dependency_management:batch_refresh_attempts'

      # The period can be 0, and the emptied-batch close waits for links written after the first empty run.
      MIN_EMPTIED_BATCH_CLOSE_GAP = 5.minutes

      private_constant :SUPPORTED_PACKAGE_MANAGERS,
        :SORTED_SEVERITY_LEVELS,
        :RUN_RATE_LIMIT_KEY,
        :RESCHEDULE_RATE_LIMIT_KEY,
        :MIN_EMPTIED_BATCH_CLOSE_GAP

      def self.execute(...)
        new(...).execute
      end

      def initialize(project:, skip_dismissed_branches: false)
        super(project: project)

        @skip_dismissed_branches = skip_dismissed_branches
      end

      def execute
        return unless project && remediation_profile
        return if run_throttled?

        # The lookup does not provision. With no account yet, UpdateService provisions it and checks.
        account = project.dependency_management_service_account
        return if account && merge_request_denial(account)

        self.remediation_count = open_remediations.size
        return execute_batched if BatchUpdates.enabled?(project: project, configuration: auto_remediation_configuration)

        refresh_open_remediations!

        SUPPORTED_PACKAGE_MANAGERS.each do |package_manager|
          break if scan_finished?

          execute_for_package_manager(package_manager)
        end
      end

      private

      attr_accessor :remediation_count, :repository_config_invalid, :merge_requests_denied
      attr_reader :skip_dismissed_branches

      def run_throttled?
        key = skip_dismissed_branches ? RESCHEDULE_RATE_LIMIT_KEY : RUN_RATE_LIMIT_KEY
        return false unless ::Gitlab::ApplicationRateLimiter.throttled?(key, scope: { project: project })

        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'DependencyManagement: scheduler run throttled',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            rate_limit_key: key
          )
        )

        true
      end

      # Open remediation MRs keyed by source branch, fetched once. The branch set decides
      # which occurrences are already covered by an open MR, apart from the remediation rows
      # of an open batch (open_batch_occurrence_ids), and the records themselves are
      # refreshed directly in refresh_open_remediations! Bounded by open_merge_requests_limit,
      # so a handful of rows - cheaper than re-querying per branch during the scan.
      def open_remediations
        return {} unless project

        DependencyManagement::SecurityUpdate::OpenRemediationsFinder
          .new(project: project)
          .execute
          .index_by(&:source_branch)
      end
      strong_memoize_attr :open_remediations

      def user_closed_remediations_finder
        DependencyManagement::SecurityUpdate::UserClosedRemediationsFinder.new(project: project)
      end
      strong_memoize_attr :user_closed_remediations_finder

      def execute_for_package_manager(package_manager)
        severity_levels.each do |severity_level|
          break if scan_finished?

          execute_for_package_manager_and_severity_level(package_manager, severity_level)
        end
      end

      def execute_for_package_manager_and_severity_level(package_manager, severity_level)
        finder = DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder.new(
          project: project,
          package_manager: package_manager,
          severity_level: severity_level
        )

        finder.execute_in_batches do |occurrences|
          # Leaving only the inner loop would still fetch every remaining batch.
          break if scan_finished?

          occurrences.each do |occurrence|
            break if scan_finished?

            schedule_remediation(occurrence)
          end
        end
      end

      # An invalid repository config fails every remediation on the project the
      # same way, and a failure never counts toward the limit, so without this
      # the scan would run every occurrence through UpdateService. A denial
      # likewise holds for every occurrence.
      def scan_finished?
        repository_config_invalid || merge_requests_denied || merge_request_limit_reached?
      end

      def merge_request_limit_reached?
        # WARNING: We should be careful here. If this limit is ever configured,
        # we can end up in a situation where we have more merge requests
        # open than the limit. If that happens and we do a strict check
        # then we'll continue to open merge requests. This limit will
        # be configurable by the customer, so we need to take this into account.
        remediation_count >= max_open_merge_request_limit
      end

      def remediation_profile
        Eligibility.remediation_profile(project)
      end
      strong_memoize_attr :remediation_profile

      def auto_remediation_configuration
        Eligibility.remediation_configuration(project, profile: remediation_profile).fetch(:auto_remediation, {})
      end
      strong_memoize_attr :auto_remediation_configuration

      def max_open_merge_request_limit
        auto_remediation_configuration[:open_merge_requests_limit]
      end
      strong_memoize_attr :max_open_merge_request_limit

      def severity_levels
        threshold_index = SORTED_SEVERITY_LEVELS.index(severity_threshold)

        return SORTED_SEVERITY_LEVELS unless threshold_index

        SORTED_SEVERITY_LEVELS.first(threshold_index + 1)
      end
      strong_memoize_attr :severity_levels

      def severity_threshold
        auto_remediation_configuration[:severity_level].to_sym
      end

      # @note Each occurrence gets its own pipeline and MR, so a vulnerability is individually linked,
      #   tracked, and resolved, except one an open batch MR still bumps.
      def schedule_remediation(sbom_occurrence)
        # Left open after batching is turned off, so a single-dependency MR would edit the same lockfile and take
        # the occurrence's remediation row from the batch.
        return if open_batch_occurrence_ids.include?(sbom_occurrence.id)

        vulnerability = remediable_vulnerability_for(sbom_occurrence)
        return unless vulnerability

        request = Request.new(sbom_occurrence:, vulnerability:)

        # A branch with an open MR is refreshed up front by refresh_open_remediations!,
        # not re-created here.
        return if open_remediations.key?(request.source_ref)

        # On a reschedule run (after a dismissed update freed a slot), don't re-pick a
        # branch a user already closed - hand the slot to the next fresh candidate.
        # Initial runs still re-evaluate it so a newer version can resurface.
        return if skip_dismissed_branches && previously_dismissed?(sbom_occurrence, request)

        response = UpdateService.new(project:).execute(request)
        self.repository_config_invalid = true if invalid_repository_config?(response)
        self.merge_requests_denied = true if denial_response?(response)

        return unless response.success?

        self.remediation_count += 1

        track_internal_event(
          "trigger_dependency_management_auto_remediation_request",
          project: project,
          additional_properties: {
            purl_type: sbom_occurrence.component.purl_type
          }
        )
      end

      # @note Read from the open remediation rows, not the links, because a failed bump and a link a person added
      #   keep their link while the batch commit does not bump the dependency.
      def open_batch_occurrence_ids
        batches = open_remediations.values_at(*open_batch_source_refs)

        ::DependencyManagement::Remediation.open_occurrence_ids_for_merge_requests(project, batches).to_set
      end
      strong_memoize_attr :open_batch_occurrence_ids

      # Refreshes each currently open remediation MR directly via its linked vulnerability,
      # rather than waiting to encounter it again during the occurrence scan below. A branch's
      # vulnerability can be dismissed, resolved, or fall outside the current severity/package
      # manager configuration without ever reappearing in that scan, which would otherwise
      # leave the scan unable to stop early even after the open MR limit is reached.
      def refresh_open_remediations!
        open_remediations.each_value do |merge_request|
          # Batch merge requests refresh in refresh_open_batch_remediations! instead.
          next if BatchRequest.batch_branch?(merge_request.source_branch)

          request = refresh_request_for(merge_request)
          next unless request

          next unless refresh_open_remediation?(merge_request)

          response = UpdateService.new(project:).execute(request)
          reset_window_after_hold(merge_request, response) if UpdateService.held?(response)

          # UpdateService has already logged why it left the branch alone.
          next if response.success? || UpdateService.skipped?(response)

          # UpdateService has already logged the reason once for the project.
          if invalid_repository_config?(response)
            self.repository_config_invalid = true
            break
          end

          if denial_response?(response)
            self.merge_requests_denied = true
            break
          end

          Gitlab::AppLogger.error(
            build_structured_payload_labkit(
              message: 'DependencyManagement: failed to refresh an auto-remediation merge request',
              project_id: project.id,
              merge_request_iid: merge_request.iid,
              source_branch: merge_request.source_branch,
              Labkit::Fields::ERROR_MESSAGE => response.message
            )
          )
        rescue Gitlab::Git::BaseError => e
          # A git failure on one merge request must not stop the others from refreshing.
          Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
        end
      end

      # @note A hold that lasts until someone acts on the branch is checked again after a short wait, not on every run.
      def reset_window_after_hold(merge_request, response)
        if UpdateService.lasting_hold?(response)
          RefreshCooldown.start(merge_request, period: RefreshCooldown::LASTING_HOLD_PERIOD)
        else
          RefreshCooldown.release(merge_request)
        end
      end

      def invalid_repository_config?(response)
        response.error? && response.reason == :invalid_repository_config
      end

      def denial_response?(response)
        response.error? && MERGE_REQUEST_DENIAL_REASONS.include?(response.reason)
      end

      # @return [DependencyManagement::SecurityUpdate::Request, nil] a request built from the
      # merge request's linked vulnerability and its current sbom occurrence in this project,
      # or nil when the vulnerability is no longer active or no longer has a fix available.
      def refresh_request_for(merge_request)
        # max_by rather than last: the links are preloaded, so relation ordering no longer
        # applies and the most recent link has to be picked explicitly.
        vulnerability = merge_request.vulnerability_merge_request_links.max_by(&:id)&.vulnerability
        return unless vulnerability
        return unless Eligibility.active_and_remediable?(vulnerability)

        sbom_occurrence = vulnerability.sbom_occurrences.first
        return unless sbom_occurrence

        Request.new(sbom_occurrence:, vulnerability:)
      end

      # An open MR is normally left alone: refreshing it on every pipeline would run a
      # workload each time. Two cases still warrant a re-run.
      #
      # @return [Boolean] true when the open remediation MR should be refreshed rather than
      # skipped.
      def refresh_open_remediation?(merge_request)
        # Re-resolve once the cooldown has elapsed, so a newer patched version
        # (e.g. 5.6.0 -> 5.6.2) reaches the open MR without a workload per pipeline.
        # Checked first: the conflict state cannot change the answer when a refresh is
        # already due, and reading it is the more expensive of the two.
        if RefreshCooldown.elapsed?(merge_request)
          RefreshCooldown.hold_head(merge_request)

          return true
        end

        # A conflicted MR stays conflicted until its branch is rebuilt on the target, and a
        # workload that doesn't commit leaves the branch as it is, so the conflict path is
        # limited per branch head.
        return false unless conflicted_remediation?(merge_request)

        return false unless RefreshCooldown.conflict_refresh_due?(merge_request)

        # Counts as this window's refresh, so the cooldown cannot expire under the workload.
        RefreshCooldown.start(merge_request)

        log_conflicted_refresh(merge_request)

        true
      end

      # @return [Boolean] true when the merge request is confirmed conflicted with its
      # target branch.
      #
      # Deliberately narrow: both branches must still exist. A missing branch is a
      # different failure mode (e.g. deleted out-of-band) that this refresh path isn't
      # meant to paper over.
      #
      # Reads the recorded state rather than recomputing it: recomputing takes a
      # per-merge-request lease and hits Gitaly, and a stale answer only delays a refresh.
      def conflicted_remediation?(merge_request)
        return false unless merge_request.source_branch_exists? && merge_request.target_branch_exists?

        # GitLab records "nothing to merge" as the same unmergeable state as a real conflict,
        # so a branch still sitting at its target would be refreshed on every scheduler run.
        return false if merge_request.source_branch_sha == merge_request.target_branch_sha

        conflict_check = ::MergeRequests::Mergeability::CheckConflictStatusService
          .new(merge_request: merge_request, params: {})
          .execute

        if conflict_check.checking?
          merge_request.check_mergeability(async: true)

          return false
        end

        conflict_check.failed?
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, source_branch: merge_request.source_branch)
        false
      end

      def log_conflicted_refresh(merge_request)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'DependencyManagement: refreshing a conflicted auto-remediation merge request',
            project_id: project.id,
            merge_request_iid: merge_request.iid,
            source_branch: merge_request.source_branch
          )
        )
      end

      # Falls back to the branch check for dismissals that predate the table.
      def previously_dismissed?(sbom_occurrence, request)
        return true if ::DependencyManagement::Remediation.for_occurrence(project, sbom_occurrence)&.dismissed?

        user_closed_remediations_finder.dismissed_branch?(request.source_ref)
      end

      # @note Picks the most severe active vulnerability with a known fix within the severity threshold,
      #   the lower id first.
      def remediable_vulnerability_for(sbom_occurrence)
        # The finder's threshold reads highest_severity, which counts vulnerabilities with no fix and is
        # only written at ingestion, so without this check the pick can fall below the threshold.
        sbom_occurrence.vulnerabilities
          .sort_by { |v| [-Vulnerability.severities[v.severity], v.id] }
          .find { |v| within_severity_threshold?(v) && Eligibility.active_and_remediable?(v) }
      end

      # @note Reads the same levels as the finder, so an info or unknown threshold means low and
      #   above, as the profile drawer shows it.
      def within_severity_threshold?(vulnerability)
        severity_levels.include?(vulnerability.severity.to_sym)
      end

      def execute_batched
        refresh_open_remediations!
        return if repository_config_invalid || merge_requests_denied

        groups = collect_batch_groups
        refresh_open_batch_remediations!(groups)

        if repository_config_invalid || merge_requests_denied
          # Batches may have refreshed before the stop, so the run is still logged.
          log_batched_run
          return
        end

        close_emptied_batch_remediations!

        groups.each do |key, requests|
          next if open_batch?(key)
          break if scan_finished?

          submit_batch(BatchRequest.new(requests: requests))
        end

        log_batched_run
      end

      # @note A forced commit replaces the branch, so a refresh re-runs the lockfile's whole current batch. It takes
      #   no slot, as remediation_count already counts the merge request.
      def refresh_open_batch_remediations!(groups)
        groups.each do |key, requests|
          merge_request = open_remediations[BatchRequest.source_ref_for(*key)]
          next unless merge_request

          # Checked before the cooldown, as reading RefreshCooldown.elapsed? claims its window even with no refresh.
          skip_reason = refresh_skip_reason(merge_request)
          if skip_reason
            batched_run_skips[skip_reason] << merge_request.source_branch
            next
          end

          uncovered_ids = uncovered_occurrence_ids(merge_request, requests)
          unattempted_ids = unattempted_occurrence_ids(merge_request, uncovered_ids)
          # An uncovered occurrence not yet attempted refreshes at once. Only a batch without one reads the cooldown.
          next unless unattempted_ids.any? || refresh_open_remediation?(merge_request)

          unless WorkloadInFlight.claim(project, merge_request.source_branch)
            batched_run_skips[:refresh_claim_lost] << merge_request.source_branch
            next
          end

          begin
            if unattempted_ids.any?
              # A failure keeps the window and the attempt, as in the single-dependency refresh, so it is not followed
              # by another refresh on the next run. A hold gives the window back in handle_batch_refresh_response,
              # or leaves a short one when the hold lasts.
              RefreshCooldown.start(merge_request)
              record_attempted_occurrences(merge_request, unattempted_ids)
              RefreshCooldown.hold_head(merge_request)
              log_new_findings_refresh(merge_request, unattempted_ids)
            end

            response = UpdateService.new(project:).execute(BatchRequest.new(requests: requests))
          ensure
            WorkloadInFlight.release(project, merge_request.source_branch) unless response&.success?
          end

          handle_batch_refresh_response(merge_request, response,
            new_finding: unattempted_ids.any?, uncovered_ids: uncovered_ids)
          break if repository_config_invalid || merge_requests_denied
        rescue Gitlab::Git::BaseError => e
          # A git failure on one batch must not stop the others from refreshing.
          Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
          batched_run_skips[:refresh_failed] << merge_request.source_branch
        end
      end

      def refresh_skip_reason(merge_request)
        return :refresh_in_flight if claimed_source_refs.include?(merge_request.source_branch)

        :refresh_backed_off if backed_off_batch_branch?(merge_request.source_branch)
      end

      # @note UpdateService has already logged why it skipped a refresh, and posted the hold note for a hold.
      def handle_batch_refresh_response(merge_request, response, new_finding:, uncovered_ids:)
        if response.success?
          batched_run_counts[:refreshed_lockfiles] += 1
          track_batch_refresh(merge_request, new_finding:)
        elsif UpdateService.skipped?(response)
          batched_run_skips[:refresh_held] << merge_request.source_branch

          if UpdateService.held?(response)
            reset_window_after_hold(merge_request, response)
            explain_waiting_finding(merge_request, uncovered_ids, response.reason)
          end
        elsif invalid_repository_config?(response)
          self.repository_config_invalid = true
        elsif denial_response?(response)
          self.merge_requests_denied = true
        else
          batched_run_skips[:refresh_failed] << merge_request.source_branch
          Gitlab::AppLogger.error(
            build_structured_payload_labkit(
              message: 'DependencyManagement: failed to refresh a batch merge request',
              Labkit::Fields::GL_PROJECT_ID => project.id,
              merge_request_iid: merge_request.iid,
              source_branch: merge_request.source_branch,
              Labkit::Fields::ERROR_MESSAGE => response.message
            )
          )
        end
      end

      # @note A conflict refresh counts as cooldown, as refresh_open_remediation? does not say which path allowed it.
      def track_batch_refresh(merge_request, new_finding:)
        track_internal_event(
          'refresh_dependency_management_batch_merge_request',
          project: project,
          additional_properties: { label: new_finding ? 'new_finding' : 'cooldown', value: merge_request.id }
        )
      end

      # @note Uncovered rather than unattempted, as a finding attempted by a held refresh still waits.
      def explain_waiting_finding(merge_request, uncovered_ids, reason)
        return if uncovered_ids.empty?

        author = project.dependency_management_service_account
        return unless author

        PausedRefreshNote.note_waiting_finding(merge_request:, author:, reason:)
      end

      def log_new_findings_refresh(merge_request, occurrence_ids)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'DependencyManagement: refreshing a batch merge request for new findings',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            merge_request_iid: merge_request.iid,
            occurrence_ids: occurrence_ids
          )
        )
      end

      def unattempted_occurrence_ids(merge_request, uncovered_ids)
        return uncovered_ids if uncovered_ids.empty?

        uncovered_ids - attempted_occurrence_ids(merge_request)
      end

      # @note OpenRemediationsFinder preloads the links, so only the dismissed rows take a query. An occurrence the
      #   batch did not update is uncovered unless the merge request links one of its vulnerabilities, from any source.
      #   Its attempt record paces it. A closed version gets no link, so a dismissed occurrence waits for the cooldown.
      def uncovered_occurrence_ids(merge_request, requests)
        covered = merge_request.vulnerability_merge_request_links.flat_map do |link|
          link.vulnerability.sbom_occurrences.map(&:id)
        end

        uncovered = requests.map(&:sbom_occurrence).reject { |occurrence| covered.include?(occurrence.id) }
        return [] if uncovered.empty?

        uncovered.map(&:id) - ::DependencyManagement::Remediation.dismissed_for_occurrences(project, uncovered).keys
      end

      # @note A failing workload writes no links, so without this record a batch would refresh for the same
      #   occurrences on every run. Empty on a Redis error, as the claim still gates the refresh.
      def attempted_occurrence_ids(merge_request)
        Gitlab::Redis::SharedState.with { |redis| redis.smembers(attempted_occurrences_key(merge_request)) }.map(&:to_i)
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
        []
      end

      # @note The record lasts RefreshCooldown::PERIOD, as a repeat attempt after a failure waits for the cooldown.
      def record_attempted_occurrences(merge_request, occurrence_ids)
        key = attempted_occurrences_key(merge_request)

        Gitlab::Redis::SharedState.with do |redis|
          redis.multi do |multi|
            multi.sadd(key, occurrence_ids)
            multi.expire(key, RefreshCooldown::PERIOD.to_i)
          end
        end
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
      end

      def attempted_occurrences_key(merge_request)
        "#{ATTEMPTED_OCCURRENCES_KEY_PREFIX}:#{merge_request.id}"
      end

      # @note Walks every severity level down to the threshold, critical first, so severity decides which
      #   requests fill a full batch, not which lockfile they join. Stops once no lockfile can join or grow.
      def collect_batch_groups
        groups = Hash.new { |hash, key| hash[key] = [] }

        SUPPORTED_PACKAGE_MANAGERS.each do |package_manager|
          # This package manager has no group yet, so only a lockfile that can join would add requests.
          next unless lockfile_can_join?(groups, package_manager)

          severity_levels.each do |severity_level|
            break if batch_groups_full?(groups, package_manager)

            DependencyManagement::SecurityUpdate::VulnerableSbomOccurrencesFinder.new(
              project: project,
              package_manager: package_manager,
              severity_level: severity_level
            ).execute_in_batches do |batch|
              occurrences = batch.to_a
              # Request#source_ref reads each occurrence's version, and the trigger event its purl type.
              ActiveRecord::Associations::Preloader.new(
                records: occurrences, associations: [:component_version, :component]
              ).call
              occurrences.each { |occurrence| add_to_batch_group(groups, occurrence) }

              # Leaving only the outer loops would still fetch every remaining page.
              break if batch_groups_full?(groups, package_manager)
            end
          end
        end

        groups
      end

      # @param groups [Hash{Array(String, String) => Array<DependencyManagement::SecurityUpdate::Request>}]
      # @param occurrence [Sbom::Occurrence]
      # @return [void]
      #
      # @note Admission and the cap are checked before the Request is built, as building it is the
      #   expensive part.
      # @note The emptied-batch close reads batch_source_refs_with_findings, so a return added before the line that
      #   fills it makes the close treat that lockfile's batch as emptied.
      def add_to_batch_group(groups, occurrence)
        # A batch commits to its lockfile, so without one the workload would be refused on every run.
        return if occurrence.input_file_path.blank?

        key = [occurrence.package_manager, occurrence.input_file_path.to_s]
        return unless groups.key?(key) || new_lockfile_allowed?(groups, key)

        requests = groups.fetch(key, [])
        if batch_full?(requests) && requests.none? { |request| request.dependency == occurrence.component_name }
          batched_run_counts[:capped_occurrences] += 1
          return
        end

        vulnerability = remediable_vulnerability_for(occurrence)
        return unless vulnerability

        # Before the single-dependency check, as a finding an open single-dependency merge request covers still
        # keeps its lockfile's batch open.
        batch_source_refs_with_findings << BatchRequest.source_ref_for(*key)

        request = Request.new(sbom_occurrence: occurrence, vulnerability: vulnerability, target_ref: default_branch)
        # An open single-dependency merge request keeps refreshing the occurrence it covers.
        return if open_remediations.key?(request.source_ref)

        groups[key] << request
      end

      # @note A lockfile with an open batch merge request joins without a new slot, as remediation_count already counts
      #   its merge request. One with a workload in flight already holds a slot, and on a reschedule run one a
      #   maintainer closed gets none. One whose workload failed gets none until its back-off ends. Any other
      #   lockfile joins while the slots last.
      def new_lockfile_allowed?(groups, key)
        return true if open_batch?(key)

        source_ref = BatchRequest.source_ref_for(*key)

        if in_flight_source_refs.include?(source_ref)
          batched_run_skips[:in_flight] << source_ref
          return false
        end

        if backed_off_batch_branch?(source_ref)
          batched_run_skips[:backed_off] << source_ref
          return false
        end

        unless slots_taken(groups) < max_open_merge_request_limit
          batched_run_skips[:limit] << source_ref
          return false
        end

        if skip_dismissed_branches && dismissed_batch_branch?(source_ref)
          batched_run_skips[:dismissed] << source_ref
          return false
        end

        true
      end

      # @note Leaves open batches out, as remediation_count already counts their merge requests.
      def slots_taken(groups)
        remediation_count + in_flight_source_refs.size + groups.each_key.count { |key| !open_batch?(key) }
      end

      # @note Only the groups of this package manager can still grow, as occurrences are keyed by package manager.
      def batch_groups_full?(groups, package_manager)
        return false if lockfile_can_join?(groups, package_manager)

        groups.all? { |(manager, _), requests| manager != package_manager || batch_full?(requests) }
      end

      # @note An open batch is known only by its branch, so its package manager is read from the branch prefix.
      # @note The emptied-batch close relies on this: an open batch with no group keeps its lockfile in the scan.
      def lockfile_can_join?(groups, package_manager)
        return true if slots_taken(groups) < max_open_merge_request_limit

        prefix = "#{BatchRequest::BRANCH_PREFIX}/#{package_manager}/"
        collected = groups.each_key.map { |key| BatchRequest.source_ref_for(*key) }
        (open_batch_source_refs - collected).any? { |source_ref| source_ref.start_with?(prefix) }
      end

      # @param requests [Array<DependencyManagement::SecurityUpdate::Request>]
      # @return [Boolean]
      # @note Counts dependencies, as two occurrences of one package are one update to the updater.
      def batch_full?(requests)
        requests.map(&:dependency).uniq.size >= max_updates_per_batch
      end

      # @note Claimed branches with no open merge request yet, which count against the open merge request limit.
      def in_flight_source_refs
        claimed_source_refs.reject { |source_ref| open_remediations.key?(source_ref) }.to_set
      end
      strong_memoize_attr :in_flight_source_refs

      # @note Keeps branches with an open merge request, as a refresh writes to one.
      def claimed_source_refs
        WorkloadInFlight.source_refs(project).to_set
      end
      strong_memoize_attr :claimed_source_refs

      def open_batch_source_refs
        open_remediations.keys.select { |source_ref| BatchRequest.batch_branch?(source_ref) }.to_set
      end
      strong_memoize_attr :open_batch_source_refs

      # @note Memoized per lockfile, as slots_taken checks every collected lockfile on each occurrence of a lockfile
      #   not yet collected.
      def open_batch?(key)
        strong_memoize_with(:open_batch, key) do
          open_batch_source_refs.include?(BatchRequest.source_ref_for(*key))
        end
      end

      # @param source_ref [String]
      # @return [Boolean]
      # @note Memoized per branch, as admission asks once for each occurrence of a lockfile not yet admitted.
      def dismissed_batch_branch?(source_ref)
        strong_memoize_with(:dismissed_batch_branch, source_ref) do
          user_closed_remediations_finder.dismissed_branch?(source_ref)
        end
      end

      # @note Memoized per branch, as admission asks once for each occurrence of a lockfile not yet admitted.
      def backed_off_batch_branch?(source_ref)
        strong_memoize_with(:backed_off_batch_branch, source_ref) do
          WorkloadInFlight.backed_off?(project, source_ref)
        end
      end

      # @note Filled by collect_batch_groups. Complete for every open batch, as the scan does not stop while an open
      #   batch has no group. The branch of a lockfile without an open batch may be missing.
      def batch_source_refs_with_findings
        Set.new
      end
      strong_memoize_attr :batch_source_refs_with_findings

      # @note An emptied batch would hold an open merge request slot for nothing. The service account closes it, so
      #   TrackClosedMrWorker records no dismissal.
      def close_emptied_batch_remediations!
        first_found_by_id = EmptiedBatchMarks.first_found(project)
        kept_marks = {}

        (open_batch_source_refs - batch_source_refs_with_findings).each do |source_ref|
          merge_request = open_remediations[source_ref]
          first_found = first_found_by_id[merge_request.id]
          batched_run_counts[:emptied_lockfiles] += 1
          kept_marks[merge_request.id] = first_found || Time.current
          next unless emptied_batch_close_due?(first_found)
          # A person reopened it, so merging or closing it is theirs. Checked first, so it takes no claim.
          next if closed_by_service_account_before?(merge_request)

          # A workload in flight, claimed before or during the run, would open a second merge request on the branch.
          next unless WorkloadInFlight.claim(project, source_ref)

          begin
            close_emptied_batch(merge_request)
          ensure
            WorkloadInFlight.release(project, source_ref)
          end

          kept_marks.except!(merge_request.id) unless merge_request.opened?
        end

        # Most runs have no marks, so they skip the write. A failed read leaves the old marks only on a run with no
        # emptied batch. Otherwise it marks them as first found now, which delays their close by one gap, as a lost
        # mark does.
        EmptiedBatchMarks.replace(project, kept_marks) unless first_found_by_id.empty? && kept_marks.empty?
      end

      # @note Only a second empty run closes it, as a wrong close lets the next batch replace a person's commits. The
      #   gap, the larger of the period and MIN_EMPTIED_BATCH_CLOSE_GAP, is checked here, as a reschedule run has its
      #   own limit and can follow a run within minutes.
      def emptied_batch_close_due?(first_found)
        return false unless first_found

        gap = [
          Gitlab::CurrentSettings.security_update_scheduler_project_period_in_seconds,
          MIN_EMPTIED_BATCH_CLOSE_GAP.to_i
        ].max

        Time.current - first_found >= gap
      end

      # @note Reads the state events, as a reopen clears metrics.latest_closed_by_id.
      def closed_by_service_account_before?(merge_request)
        service_account.resource_state_events.closed.by_merge_request(merge_request).exists?
      end

      # @note Closed before the note, so a failed note is not repeated: the next run no longer sees the merge request.
      def close_emptied_batch(merge_request)
        # A person or another run may have closed it since this run loaded it.
        return unless merge_request.reset.opened?

        begin
          ::MergeRequests::CloseService.new(project: project, current_user: service_account).execute(merge_request)
        rescue StandardError => e
          # A side effect can raise after the state change, so the state decides what follows.
          Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
        end

        unless merge_request.closed?
          Gitlab::ErrorTracking.track_exception(
            ActiveRecord::RecordNotSaved.new('The merge request is still open', merge_request),
            project_id: project.id, merge_request_iid: merge_request.iid
          )
          return
        end

        # A person's close after the guard makes this close a no-op and names them as the closer. A close that raised
        # before recording its closer leaves none, so it still counts.
        closed_by_id = merge_request.reload_metrics&.latest_closed_by_id
        return if closed_by_id && closed_by_id != service_account.id

        batched_run_counts[:closed_lockfiles] += 1
        log_emptied_batch_close(merge_request)

        EmptiedBatchNote.post(merge_request: merge_request, author: service_account)
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, merge_request_iid: merge_request.iid)
      end

      def log_emptied_batch_close(merge_request)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'DependencyManagement: closed a batch merge request whose lockfile has no findings left',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            merge_request_iid: merge_request.iid,
            source_branch: merge_request.source_branch
          )
        )
      end

      def service_account
        project.dependency_management_service_account
      end
      strong_memoize_attr :service_account

      # @param batch [DependencyManagement::SecurityUpdate::BatchRequest]
      # @return [void]
      def submit_batch(batch)
        return unless WorkloadInFlight.claim(project, batch.source_ref)

        begin
          response = UpdateService.new(project:).execute(batch)
        ensure
          WorkloadInFlight.release(project, batch.source_ref) unless response&.success?
        end

        self.repository_config_invalid = true if invalid_repository_config?(response)
        self.merge_requests_denied = true if denial_response?(response)
        return unless response.success?

        self.remediation_count += 1
        batched_run_counts[:submitted_lockfiles] += 1

        # One event per request, so per vulnerable occurrence, the same unit as the single-dependency flow.
        Gitlab::InternalEvents.with_batched_redis_writes do
          batch.requests.each do |request|
            track_internal_event(
              "trigger_dependency_management_auto_remediation_request",
              project: project,
              additional_properties: { purl_type: request.sbom_occurrence.component.purl_type }
            )
          end
        end
      end

      # @return [Hash{Symbol => Set<String>}] lockfile branches left out of this run, by reason
      def batched_run_skips
        Hash.new { |hash, reason| hash[reason] = Set.new }
      end
      strong_memoize_attr :batched_run_skips

      # @return [Hash{Symbol => Integer}]
      def batched_run_counts
        Hash.new(0)
      end
      strong_memoize_attr :batched_run_counts

      def log_batched_run
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'DependencyManagement: batched scheduler run',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            submitted_lockfiles: batched_run_counts[:submitted_lockfiles],
            in_flight_lockfiles: batched_run_skips[:in_flight].size,
            limited_lockfiles: batched_run_skips[:limit].size,
            dismissed_lockfiles: batched_run_skips[:dismissed].size,
            backed_off_lockfiles: batched_run_skips[:backed_off].size,
            capped_occurrences: batched_run_counts[:capped_occurrences],
            refreshed_lockfiles: batched_run_counts[:refreshed_lockfiles],
            refresh_in_flight_lockfiles: batched_run_skips[:refresh_in_flight].size,
            refresh_held_lockfiles: batched_run_skips[:refresh_held].size,
            refresh_failed_lockfiles: batched_run_skips[:refresh_failed].size,
            refresh_claim_lost_lockfiles: batched_run_skips[:refresh_claim_lost].size,
            refresh_backed_off_lockfiles: batched_run_skips[:refresh_backed_off].size,
            emptied_lockfiles: batched_run_counts[:emptied_lockfiles],
            closed_lockfiles: batched_run_counts[:closed_lockfiles]
          )
        )
      end

      # @return [Integer]
      def max_updates_per_batch
        auto_remediation_configuration[:max_updates_per_batch]
      end
      strong_memoize_attr :max_updates_per_batch

      # @return [String, nil]
      # @note Passed to each batched Request, which would otherwise load the project and read its
      #   default branch once per occurrence.
      def default_branch
        project.default_branch
      end
      strong_memoize_attr :default_branch
    end
  end
end
