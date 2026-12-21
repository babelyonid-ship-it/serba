# frozen_string_literal: true

module DependencyManagement
  # Last known auto-remediation state for one dependency in one manifest.
  # Keyed on the dependency's location rather than the vulnerability it fixes:
  # one bump resolves however many vulnerabilities that dependency has.
  class Remediation < ::SecApplicationRecord
    self.table_name = 'dependency_management_remediations'

    STATES = {
      open: 0,
      dismissed: 1,
      merged: 2
    }.freeze

    UNIQUE_INDEX = :idx_dm_remediations_on_project_purl_package_path_and_version

    belongs_to :project, optional: false
    belongs_to :merge_request, optional: true
    # The database cascade deletes these with the row.
    has_many :dismissals, class_name: 'DependencyManagement::RemediationDismissal', inverse_of: :remediation

    enum :purl_type, ::Enums::Sbom.purl_types
    enum :state, STATES

    # A nil id would otherwise match every row the loose foreign key orphaned.
    scope :for_merge_request, ->(merge_request) do
      merge_request.id ? where(merge_request_id: merge_request.id) : none
    end

    # Ingestion writes the same name to the component and the occurrence, and
    # matching on the component lets the lookup use its unique index.
    scope :without_installed_occurrence, -> do
      where_not_exists(
        ::Sbom::Occurrence
          .joins(:component, :component_version)
          .where('sbom_occurrences.project_id = dependency_management_remediations.project_id')
          .where('sbom_components.name = dependency_management_remediations.package_name')
          .where('sbom_components.purl_type = dependency_management_remediations.purl_type')
          .where('sbom_component_versions.version = dependency_management_remediations.current_version')
          .where("COALESCE(sbom_occurrences.input_file_path, '') = dependency_management_remediations.input_file_path")
      )
    end

    validates :purl_type, presence: true
    validates :state, presence: true
    # The unique index is the real guard; this only turns a duplicate into a
    # validation error rather than RecordNotUnique for callers that save.
    validates :package_name, presence: true, length: { maximum: 255 },
      uniqueness: { scope: [:project_id, :purl_type, :input_file_path, :current_version] }
    validates :current_version, presence: true, length: { maximum: 255 }
    validates :target_version, presence: true, length: { maximum: 255 }
    # '' is an unreported path. Empty rather than NULL so the unique index
    # keeps deduping, since Postgres treats NULLs as distinct.
    validates :input_file_path, exclusion: { in: [nil] }, length: { maximum: 1024 }

    RESET = %i[merge_request_id target_version state dismissed_at updated_at].freeze
    KEEP_DISMISSAL = %i[updated_at].freeze

    private_constant :RESET, :KEEP_DISMISSAL

    # Upsert: locking is per branch, and one branch can carry several installed versions.
    def self.record_proposal(
      project:, merge_request:, purl_type:, package_name:, input_file_path:, current_version:, target_version:)
      now = Time.current
      path = input_file_path.to_s

      # Unlocked on purpose: a close racing this read and upsert ends as if it ran
      # after, a no-op because the row then tracks the new merge request.
      existing = find_by(
        project_id: project.id,
        purl_type: purl_type,
        package_name: package_name,
        input_file_path: path,
        current_version: current_version
      )

      overwrite = columns_to_overwrite(existing, target_version, purl_type, project)
      # A row closed before every close was stored holds its close only on the row, which the reset clears.
      if overwrite == RESET && existing&.dismissed?
        # A row dismissed before dismissed_at existed has no date, so take the close from its merge request.
        closed_at = existing.dismissed_at || existing.merge_request&.metrics&.latest_closed_at || now
        RemediationDismissal.record_all([dismissal_attributes(existing, now, dismissed_at: closed_at)])
      end

      # record_timestamps would read the database clock instead.
      upsert_all(
        [{
          project_id: project.id,
          merge_request_id: merge_request.id,
          purl_type: ::Enums::Sbom.purl_types[purl_type],
          package_name: package_name,
          input_file_path: path,
          current_version: current_version,
          target_version: target_version,
          state: states[:open],
          dismissed_at: nil,
          created_at: now,
          updated_at: now
        }],
        unique_by: UNIQUE_INDEX,
        update_only: overwrite,
        record_timestamps: false
      )
    end

    # @param existing [DependencyManagement::Remediation, nil] the row at this location before the upsert
    # @param target_version [String] the version now proposed
    # @param purl_type [String]
    # @param project [Project]
    # @return [Array<Symbol>] the columns the upsert overwrites
    # @note With dependency_management_exact_version_dismissals on, only the version a maintainer closed
    #   stays dismissed, since any other target is a change they have not seen. With it off, only a
    #   strictly higher target clears the dismissal.
    def self.columns_to_overwrite(existing, target_version, purl_type, project)
      return RESET unless existing&.dismissed?

      cleared =
        if Feature.enabled?(:dependency_management_exact_version_dismissals, project)
          !same_version?(target_version, existing.target_version, purl_type)
        else
          higher_version?(target_version, existing.target_version, purl_type)
        end

      cleared ? RESET : KEEP_DISMISSAL
    end
    private_class_method :columns_to_overwrite

    # @param candidate [String]
    # @param other [String]
    # @param purl_type [String, nil]
    # @yieldparam reason [String] why the two cannot be compared
    # @return [Boolean] true when both name the same version in the ecosystem's ordering
    # @note Uncomparable counts as different: re-proposing beats going quiet. Equal strings need no
    #   parsing, so a parser failure cannot resurface the version that was closed.
    def self.same_version?(candidate, other, purl_type, &on_uncomparable)
      return true if candidate == other

      compare_versions(candidate, other, purl_type, &on_uncomparable) == 0
    end

    # @param candidate [String]
    # @param other [String]
    # @param purl_type [String, nil]
    # @yieldparam reason [String] why the two cannot be compared
    # @return [Boolean]
    # @note Uncomparable counts as higher: re-proposing beats going quiet.
    def self.higher_version?(candidate, other, purl_type, &on_uncomparable)
      result = compare_versions(candidate, other, purl_type, &on_uncomparable)

      result.nil? || result > 0
    end

    # @yieldparam reason [String] why the two cannot be compared
    # @return [Integer, nil] nil when the two cannot be compared
    def self.compare_versions(candidate, other, purl_type)
      dialect = ::Enums::Sbom.semver_dialects_purl_type(purl_type)
      if dialect.blank?
        yield 'missing package type' if block_given?
        return
      end

      result = SemverDialects.parse_version(dialect, candidate) <=> SemverDialects.parse_version(dialect, other)
      yield 'versions not comparable' if result.nil? && block_given?

      result
    rescue SemverDialects::Error => e
      yield e.message if block_given?
      nil
    end
    private_class_method :compare_versions

    # Matched on the installed version too: a dismissal recorded against an
    # older install must not suppress proposals after the dependency moved.
    def self.for_occurrence(project, occurrence)
      return unless occurrence

      find_by(
        project_id: project.id,
        purl_type: occurrence.purl_type,
        package_name: occurrence.component_name,
        input_file_path: occurrence.input_file_path.to_s,
        current_version: occurrence.version
      )
    end

    # @note One query for the batch, matched as for_occurrence matches one occurrence. The key columns are
    #   NOT NULL, so a nil occurrence attribute can never match and is left out of the lookup.
    def self.dismissed_for_occurrences(project, occurrences, preload_merge_request: false)
      scope = dismissed_scope_for_occurrences(project, occurrences)
      return {} unless scope

      scope = scope.preload(merge_request: :target_project) if preload_merge_request
      rows = scope.to_a

      occurrences.each_with_object({}) do |occurrence, by_occurrence|
        row = rows.find do |candidate|
          candidate.purl_type == occurrence.purl_type.to_s &&
            candidate.package_name == occurrence.component_name &&
            candidate.input_file_path == occurrence.input_file_path.to_s &&
            candidate.current_version == occurrence.version
        end

        by_occurrence[occurrence.id] = row if row
      end
    end

    # @note An inner join rather than EXISTS, so the planner can start from the few open rows on the merge requests
    #   instead of every occurrence in the project. Matched on the location as without_installed_occurrence matches it.
    def self.open_occurrence_ids_for_merge_requests(project, merge_requests)
      return [] if merge_requests.empty?

      # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- one row per dependency a batch commit bumps
      ::Sbom::Occurrence
        .joins(:component, :component_version)
        .joins(<<~SQL)
          INNER JOIN dependency_management_remediations
            ON dependency_management_remediations.project_id = sbom_occurrences.project_id
            AND dependency_management_remediations.package_name = sbom_components.name
            AND dependency_management_remediations.purl_type = sbom_components.purl_type
            AND dependency_management_remediations.current_version = sbom_component_versions.version
            AND dependency_management_remediations.input_file_path = COALESCE(sbom_occurrences.input_file_path, '')
        SQL
        .where(project_id: project.id)
        .where(dependency_management_remediations: { state: states[:open], merge_request_id: merge_requests.map(&:id) })
        .pluck(:id)
      # rubocop:enable Database/AvoidUsingPluckWithoutLimit
    end

    def self.dismissed_scope_for_occurrences(project, occurrences)
      purl_types = occurrences.filter_map(&:purl_type).uniq
      package_names = occurrences.filter_map(&:component_name).uniq
      versions = occurrences.filter_map(&:version).uniq
      return if purl_types.empty? || package_names.empty? || versions.empty?

      dismissed.where(
        project_id: project.id,
        purl_type: purl_types,
        package_name: package_names,
        input_file_path: occurrences.map { |occurrence| occurrence.input_file_path.to_s }.uniq,
        current_version: versions
      )
    end
    private_class_method :dismissed_scope_for_occurrences

    def self.transition_for_merge_request(merge_request, state)
      dismissing = state.to_s == 'dismissed'
      now = Time.current
      # The close is the moment the decision was made, which is earlier than
      # this job runs. Anything but a dismissal leaves no dismissal to date.
      # Read before the transaction, since metrics live on the main database.
      dismissed_at = dismissing ? (merge_request.metrics&.latest_closed_at || now) : nil

      # One transaction, so a proposal in between cannot lose the close.
      transaction do
        updated = for_merge_request(merge_request).update_all(
          state: states.fetch(state.to_s), dismissed_at: dismissed_at, updated_at: now
        )

        record_dismissals(merge_request, now) if dismissing
        updated
      end
    end

    def self.record_dismissals(merge_request, now)
      closes = for_merge_request(merge_request).dismissed.map do |row|
        dismissal_attributes(row, now, dismissed_at: row.dismissed_at)
      end
      RemediationDismissal.record_all(closes)
    end
    private_class_method :record_dismissals

    def self.dismissal_attributes(row, now, dismissed_at:)
      {
        remediation_id: row.id,
        project_id: row.project_id,
        merge_request_id: row.merge_request_id,
        version: row.target_version,
        dismissed_at: dismissed_at,
        created_at: now,
        updated_at: now
      }
    end
    private_class_method :dismissal_attributes

    # Open rows no event can move: the merge request is gone, or it closed or merged before
    # its close or merge event could still land. The delete re-checks updated_at, so a row
    # moved to a new merge request after the lookup is kept.
    def self.delete_open_without_live_merge_request(settled_before:)
      open_settled = open.where(updated_at: ...settled_before)
      # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- the worker calls this per each_batch batch
      rows = open_settled.pluck(:id, :merge_request_id)
      candidates = ::MergeRequest.id_in(rows.filter_map(&:last).uniq)
      live_ids = candidates.opened_or_locked.or(candidates.updated_after(settled_before)).pluck(:id).to_set
      # rubocop:enable Database/AvoidUsingPluckWithoutLimit

      dead_ids = rows.filter_map { |id, merge_request_id| id unless live_ids.include?(merge_request_id) }
      return 0 if dead_ids.empty?

      # A row with an earlier close is kept while its dependency is installed, since deleting it would delete the
      # close. Checked only on the rows about to go, since the installed lookup is the expensive part.
      dead = open_settled.id_in(dead_ids)
      dead.where_not_exists(
        RemediationDismissal.where(RemediationDismissal.arel_table[:remediation_id].eq(arel_table[:id]))
      ).or(dead.without_installed_occurrence).delete_all
    end

    # @note Scoped to the merge request on the write, so a row another merge request claimed since it was read stays.
    def self.detach_from_merge_request(merge_request, ids)
      for_merge_request(merge_request).open.id_in(ids).update_all(merge_request_id: nil, updated_at: Time.current)
    end

    # Dismissed only, so a merged bump cannot be resurrected.
    # @note Rows go first, in one transaction with the delete, so a close still committing cannot leave an
    #   open row with its close still recorded.
    def self.withdraw_dismissal_for_merge_request(merge_request)
      transaction do
        for_merge_request(merge_request).dismissed.update_all(
          state: states[:open],
          dismissed_at: nil,
          updated_at: Time.current
        )

        RemediationDismissal.for_merge_request(merge_request).delete_all
      end
    end
  end
end
