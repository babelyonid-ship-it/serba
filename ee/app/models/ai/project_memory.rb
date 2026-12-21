# frozen_string_literal: true

module Ai
  class ProjectMemory < ApplicationRecord
    include PartitionedTable

    RETENTION_PERIOD = 30.days
    SUMMARY_MAX_LENGTH = 200
    CONTENT_MAX_LENGTH = 2048
    OPAQUE_ID_PATTERN = /\A(\d{1,19})-(\d{1,10})\z/

    self.table_name = 'p_ai_project_memories'
    self.primary_key = :id

    query_constraints :id, :created_at

    partitioned_by :created_at, strategy: :daily, retain_for: RETENTION_PERIOD

    belongs_to :project, optional: false
    belongs_to :user, optional: false
    belongs_to :source_workflow, class_name: 'Ai::DuoWorkflows::Workflow', optional: true

    validates :summary, presence: true, length: { maximum: SUMMARY_MAX_LENGTH }
    validates :content, presence: true, length: { maximum: CONTENT_MAX_LENGTH }
    validates :confidential, inclusion: { in: [true, false] }

    scope :for_user_and_project, ->(user, project) { where(user: user, project: project) }
    scope :order_by_created_at_desc, -> { order(created_at: :desc, id: :desc) }
    # @note The entry policy delegates to the project, so a caller that authorizes entries needs it loaded.
    scope :preload_project, -> { preload(:project) }
    # @note Skips the empty future partitions the partition manager creates 28 days ahead. Tomorrow's partition
    #   stays in, for app servers whose clocks run ahead.
    scope :without_future_partitions, -> { where(created_at: ...1.day.from_now) }

    # @note Each opaque ID carries `created_at` rounded down to the second, so a lookup reaches only its partitions.
    def self.with_opaque_ids(opaque_ids)
      conditions = Array(opaque_ids).filter_map { |opaque_id| OPAQUE_ID_PATTERN.match(opaque_id.to_s) }
      return none if conditions.empty?

      conditions.map do |match|
        created_at = Time.zone.at(match[2].to_i)
        where(id: match[1].to_i, created_at: created_at...(created_at + 1.second))
      end.reduce(:or)
    end

    # @note A concurrent save replacing the same rows waits on the lock, then finds them gone.
    def self.lock_opaque_ids(opaque_ids)
      with_opaque_ids(opaque_ids).lock.to_a
    end

    def self.beyond_newest(count)
      where(id: order_by_created_at_desc.offset(count).select(:id))
    end

    def opaque_id
      "#{id}-#{created_at.to_i}"
    end
  end
end
