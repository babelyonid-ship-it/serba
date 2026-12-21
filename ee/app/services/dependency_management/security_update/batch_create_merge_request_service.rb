# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Opens one merge request with one commit for a batch workload. It keeps the parent's forced commit and
    # unchanged-output skip, and replaces what assumes one vulnerability.
    class BatchCreateMergeRequestService < CreateMergeRequestService
      RemediationPair = Struct.new(:occurrence, :vulnerability, keyword_init: true)

      # @note For a pipeline the service never runs for, such as a failed or canceled one. Without this, its
      #   lockfile waits for the claim to expire. A project that holds no claim reads nothing else. A failed or
      #   canceled workload also backs its branch off, or every later run would start the same batch again.
      def self.release_claim(pipeline, reason:)
        project = pipeline.project
        return if WorkloadInFlight.source_refs(project).empty?

        variables = pipeline.builds.latest.find_by_name(WORKLOAD_JOB_NAME)&.variables
        return if variables&.[](UpdateService::REMEDIATIONS_VARIABLE)&.value.blank?

        source_ref = variables[UpdateService::SOURCE_REF_VARIABLE]&.value
        return unless BatchRequest.batch_branch?(source_ref)

        # Backed off before the release, so a scheduler run always sees the claim or the back-off.
        WorkloadInFlight.back_off(project, source_ref) if pipeline.failed? || pipeline.canceled?
        WorkloadInFlight.release(project, source_ref)

        Gitlab::AppLogger.info(
          Labkit::Fields::CLASS_NAME => name,
          message: 'DependencyManagement: released the claim of a batch workload the service did not process',
          Labkit::Fields::GL_PIPELINE_ID => pipeline.id,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          pipeline_status: pipeline.status,
          claim_release_reason: reason
        )
      end

      def initialize(project:, pipeline:, raw_remediations:)
        super(project: project, pipeline: pipeline, vulnerability: nil)

        @raw_remediations = raw_remediations
      end

      def execute
        return error_response(message: 'No remediations for the batch') if remediations.empty?
        # Checked before the commit, so a missing path leaves no branch behind.
        return error_response(message: 'The batch names no lockfile') if lockfile_path.blank?

        super
      ensure
        release_workload_claim
      end

      private

      attr_reader :raw_remediations

      # @note The parent reads it for the merge request event. Every occurrence of a batch shares its lockfile's
      #   purl type.
      def purl_type
        remediations.first.occurrence.purl_type
      end

      # @note Through the vulnerability's own occurrences, so a pair cannot name an occurrence that does not
      #   carry it, or one in another project.
      def remediations
        pairs = BatchRequest.parse_remediation_pairs(raw_remediations)
        vulnerabilities = project.vulnerabilities.with_findings
          .id_in(pairs.filter_map { |pair| pair[:vulnerability_id] })
          .index_by(&:id)
        occurrences = occurrences_by_pair(pairs, vulnerabilities.keys)

        pairs.filter_map do |pair|
          occurrence = occurrences[pair.values_at(:occurrence_id, :vulnerability_id)]
          next log_unresolved_pair(pair) unless occurrence

          RemediationPair.new(occurrence: occurrence, vulnerability: vulnerabilities[pair[:vulnerability_id]])
        end
      rescue JSON::ParserError => e
        log_unparsable_remediations(e)
        []
      end
      strong_memoize_attr :remediations

      def occurrences_by_pair(pairs, vulnerability_ids)
        links = ::Sbom::OccurrencesVulnerability.linked_id_pairs(
          occurrence_ids: pairs.filter_map { |pair| pair[:occurrence_id] }, vulnerability_ids: vulnerability_ids)
        occurrences = ::Sbom::Occurrence.id_in(links.map(&:first)).for_project(project)
          .filter_by_package_managers(Eligibility::SUPPORTED_PACKAGE_MANAGERS)
          .with_component_version
          .with_component
          .with_version
          .index_by(&:id)

        links.each_with_object({}) do |(occurrence_id, vulnerability_id), by_pair|
          by_pair[[occurrence_id, vulnerability_id]] = occurrences[occurrence_id] if occurrences[occurrence_id]
        end
      end

      def log_unresolved_pair(pair)
        Gitlab::AppLogger.warn(build_structured_payload_labkit(
          message: 'DependencyManagement: skipping a remediation pair the workload named',
          Labkit::Fields::GL_PIPELINE_ID => pipeline.id,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          occurrence_id: pair[:occurrence_id],
          vulnerability_id: pair[:vulnerability_id]
        ))

        nil
      end

      def log_unparsable_remediations(error)
        Gitlab::AppLogger.error(build_structured_payload_labkit(
          message: 'DependencyManagement: cannot parse the remediation pairs the workload carries',
          Labkit::Fields::GL_PIPELINE_ID => pipeline.id,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          Labkit::Fields::ERROR_MESSAGE => error.message
        ))
      end

      # @note The scheduler claimed the branch when it started the workload. Whatever the result, the workload
      #   is done, so the next run may start another one. A late or retried pipeline can release a newer claim,
      #   which allows one extra workload. The lease and the forced commit still leave one merge request.
      def release_workload_claim
        branch = workload_job && update_branch
        WorkloadInFlight.release(project, branch) if BatchRequest.batch_branch?(branch)
      end

      def failed_overrides_updated?
        true
      end

      # @note Each dependency is checked against its own dismissed row, instead of the parent's check of one
      #   vulnerability. Batching needs the exact-version flag, so only the closed version counts.
      def dismissal_response(output)
        return if proposed_remediations(output).empty? || fixing_remediations(output).any?

        merge_request = find_existing_merge_request
        merge_request ? skipped_refresh_response(merge_request) : skipped_response
      end

      # @note The parent's skip responses log one vulnerability, which a batch does not have. A reschedule run skips
      #   the lockfile only when a person closed its batch merge request, and would admit it again otherwise.
      def skipped_response
        reschedule_remaining_remediations if batch_closed_by_person?
        log_closed_batch_skip('DependencyManagement: skipping a batch whose every proposed version was closed')

        success_response(payload: { skipped: true })
      end

      def batch_closed_by_person?
        UserClosedRemediationsFinder.new(project: project).dismissed_branch?(update_branch)
      end

      def skipped_refresh_response(merge_request)
        RefreshCooldown.start(merge_request)
        log_closed_batch_skip('DependencyManagement: skipping a batch refresh onto versions a maintainer closed',
          merge_request_iid: merge_request.iid)

        success_response(payload: { skipped: true, merge_request: merge_request })
      end

      def log_closed_batch_skip(message, **extra)
        Gitlab::AppLogger.info(build_structured_payload_labkit(
          message: message,
          Labkit::Fields::GL_PIPELINE_ID => pipeline.id,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          source_branch: update_branch,
          **extra
        ))
      end

      def log_reproposal(_merge_request, _output)
        nil
      end

      # @note Only the dependencies the updater proposed a version for. A failed one had nothing committed.
      def proposed_remediations(output)
        remediations.select { |pair| proposed_version(output, pair.occurrence) }
      end

      # @note The updater can still land a closed version, for example when Cargo finds nothing newer that resolves.
      #   It stays in the commit, so the table marks it, and it gets no link and no remediation row.
      def fixing_remediations(output)
        proposed_remediations(output).reject { |pair| closed_version_row(output, pair.occurrence) }
      end

      def closed_version_row(output, occurrence)
        row = dismissed_rows[occurrence.id]
        version = proposed_version(output, occurrence)
        return unless row && version

        row if ::DependencyManagement::Remediation.same_version?(version, row.target_version, row.purl_type)
      end

      def dismissed_rows
        ::DependencyManagement::Remediation.dismissed_for_occurrences(
          project, remediations.map(&:occurrence).uniq, preload_merge_request: true
        )
      end
      strong_memoize_attr :dismissed_rows

      def lockfile_path
        remediations.first.occurrence.input_file_path
      end

      def title_for(_output, style)
        MergeRequestTitle.build_batch(lockfile_path, style: style)
      end

      # @note The parent's plain subject names every dependency, which runs long for a batch.
      def commit_subject(output)
        build_mr_title(output)
      end

      def build_commit_body(output)
        dependency_lines = output.dependencies.map { |dep| "#{dep.name}: #{dep.previous_version} → #{dep.version}" }
        vulnerability_lines = fixing_remediations(output).map(&:vulnerability).uniq
          .map { |vuln| "- #{vuln.title} (#{vuln.severity})" }

        <<~MSG.strip
          #{dependency_lines.join("\n")}

          This commit was automatically generated by GitLab Dependency Management
          to remediate security vulnerabilities.

          Vulnerabilities:
          #{vulnerability_lines.join("\n")}
        MSG
      end

      def render_mr_description(output)
        BatchDescription.render(lockfile_path: lockfile_path, rows: tracking_rows(output),
          updated_files: output.updated_files)
      end

      # @note One row per occurrence. A closed-version row lists no vulnerability. Every other row lists the ones the
      #   batch names for it, linked or not, so a row the commit did not update still shows what it was meant to fix.
      def tracking_rows(output)
        remediations.group_by(&:occurrence).map do |occurrence, pairs|
          failure = output.failure_for(updater_name(occurrence))
          closed_version = closed_version_for(output, occurrence)

          BatchDescription::Row.new(
            package: occurrence.component_name,
            from: occurrence.version,
            to: proposed_version(output, occurrence),
            vulnerabilities: (closed_version ? [] : pairs).map do |pair|
              BatchDescription::Vulnerability.new(
                severity: pair.vulnerability.severity,
                url: Gitlab::Routing.url_helpers.project_security_vulnerability_url(project, pair.vulnerability)
              )
            end,
            failure_reason: failure&.reason,
            failure_stage: failure&.stage,
            kept_dependency: failure&.kept_dependency,
            closed_version: closed_version
          )
        end
      end

      def closed_version_for(output, occurrence)
        row = closed_version_row(output, occurrence)
        return unless row

        BatchDescription::ClosedEarlier.new(
          version: row.target_version,
          merge_request_reference: row.merge_request&.to_reference(project),
          closed_at: row.dismissed_at
        )
      end

      def link_vulnerability_to_merge_request(merge_request, output)
        fixing_pairs = fixing_remediations(output)
        fixing_pairs.map(&:vulnerability).uniq.each { |vuln| link_vulnerability(merge_request, vuln) }
        unlink_unfixed_vulnerabilities(merge_request, fixing_pairs)
      end

      # @note A dependency left in the batch with no link, and not dismissed, is uncovered for the scheduler, which
      #   refreshes the batch for it at most once per RefreshCooldown::PERIOD, on the new-finding path. Its attempt
      #   record sets that pace.
      def unlink_unfixed_vulnerabilities(merge_request, fixing_pairs)
        dropped = unfixed_links(merge_request, fixing_pairs)
        return if dropped.empty?

        ::Vulnerabilities::MergeRequestLink.id_in(dropped.map(&:id)).delete_all
        # The delete trigger updates vulnerability_reads but not Elasticsearch, which the upsert reindexes.
        dropped.map(&:vulnerability).each do |vulnerability|
          Vulnerabilities::Reads::UpsertService.new(
            vulnerability,
            { has_merge_request: vulnerability.merge_request_links.exists? },
            projects: project,
            findings: Array(vulnerability.finding)
          ).execute
        rescue StandardError => e
          log_error(e)
        end
      rescue StandardError => e
        log_error(e)
      end

      # @note A link stays while the batch updates any occurrence of its vulnerability, because a new vulnerability on
      #   a dependency the batch still bumps replaces the old one in the batch without dropping the dependency.
      def unfixed_links(merge_request, fixing_pairs)
        fixing_vulnerability_ids = fixing_pairs.map { |pair| pair.vulnerability.id }
        candidates = merge_request.vulnerability_merge_request_links.source_auto_remediation
          .with_vulnerability_findings.reject { |link| fixing_vulnerability_ids.include?(link.vulnerability_id) }
        return [] if candidates.empty?

        still_fixed = ::Sbom::OccurrencesVulnerability.linked_id_pairs(
          occurrence_ids: fixing_pairs.map { |pair| pair.occurrence.id },
          vulnerability_ids: candidates.map(&:vulnerability_id)
        ).map(&:last)

        candidates.reject { |link| still_fixed.include?(link.vulnerability_id) }
      end

      def record_remediation(merge_request, output)
        fixing_remediations(output).map(&:occurrence).uniq.each do |occurrence|
          next unless occurrence.purl_type

          ::DependencyManagement::Remediation.record_proposal(
            project: project,
            merge_request: merge_request,
            purl_type: occurrence.purl_type,
            package_name: occurrence.component_name,
            input_file_path: occurrence.input_file_path,
            current_version: occurrence.version,
            target_version: proposed_version(output, occurrence)
          )
        rescue StandardError => e
          log_error(e)
        end

        detach_dropped_rows(merge_request, output)
      end

      # @note A row closes or merges with its merge request, so a row for a dependency this commit no longer bumps
      #   would record a decision about a change the merge request does not hold. A batch has one lockfile and purl
      #   type, so the package name and installed version identify the row.
      def detach_dropped_rows(merge_request, output)
        proposed = proposed_remediations(output).map do |pair|
          [pair.occurrence.component_name, pair.occurrence.version]
        end
        dropped = ::DependencyManagement::Remediation.for_merge_request(merge_request).open
          .reject { |row| proposed.include?([row.package_name, row.current_version]) }
        return if dropped.empty?

        ::DependencyManagement::Remediation.detach_from_merge_request(merge_request, dropped.map(&:id))
      rescue StandardError => e
        log_error(e)
      end

      # @note The updater reports one change per package name. When the batch holds two installed versions of a
      #   package, only the one the change moved from gets the new version.
      def proposed_version(output, occurrence)
        change = output.change_for(updater_name(occurrence))
        return unless change
        return change.version unless shared_name?(occurrence) && change.previous_version.present?

        change.version if change.previous_version == occurrence.version
      end

      def shared_name?(occurrence)
        occurrence_counts_by_name[updater_name(occurrence)] > 1
      end

      def occurrence_counts_by_name
        remediations.map(&:occurrence).uniq.map { |occurrence| updater_name(occurrence) }.tally.tap do |counts|
          counts.default = 0
        end
      end
      strong_memoize_attr :occurrence_counts_by_name

      def updater_name(occurrence)
        JobBuilder.updater_dependency_name(occurrence.package_manager, occurrence.component_name.to_s)
      end
    end
  end
end
