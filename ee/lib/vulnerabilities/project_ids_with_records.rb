# frozen_string_literal: true

module Vulnerabilities
  # `has_vulnerabilities` can be false for a project that has vulnerability rows, so the rows are checked too.
  # Projects with the setting stay in, so callers only add projects to the ones the setting alone would give.
  class ProjectIdsWithRecords
    Result = Data.define(:reads_ids, :statistics_ids)

    def self.for_project_ids(project_ids)
      return Result.new(reads_ids: Set.new, statistics_ids: Set.new) if project_ids.empty?

      flagged_ids = ProjectSetting.for_projects(project_ids).has_vulnerabilities.pluck_primary_key
      unflagged_ids = project_ids - flagged_ids

      Result.new(
        reads_ids: (flagged_ids + Vulnerabilities::Read.project_ids_with_reads(unflagged_ids)).to_set,
        statistics_ids: (flagged_ids + Vulnerabilities::Statistic.project_ids_with_statistics(unflagged_ids)).to_set
      )
    end
  end
end
