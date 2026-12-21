# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class WorkflowsWorkload < ::ApplicationRecord
      self.table_name = :duo_workflows_workloads
      belongs_to :workflow, class_name: 'Ai::DuoWorkflows::Workflow'
      belongs_to :workload, class_name: 'Ci::Workloads::Workload'
      belongs_to :project

      validates :project, presence: true
      validates :workflow, presence: true
      validates :workload, presence: true

      # @note Counts the session's CI jobs created at or after `time`, and stops at `limit` in the query, however many
      #   jobs the session has. The jobs live in the CI database, so their ids are read from this table first.
      def self.count_workloads_since(workflow, time, limit:)
        workflow.workloads.where(created_at: time..).limit(limit).count
      end
    end
  end
end
