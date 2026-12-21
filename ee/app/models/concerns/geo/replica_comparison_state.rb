# frozen_string_literal: true

module Geo
  module ReplicaComparisonState
    extend ActiveSupport::Concern
    extend ::Gitlab::Utils::Override

    MAX_INCOMPLETE_REPLICA_COMPARISONS = 3

    included do
      enum :replica_comparison_state, { none: 0, suspected: 1, disagreement: 2 }, prefix: :replica_comparison
    end

    # @note Returns true only when this call moved the row from none to suspected, and updates the receiver.
    #   The conditional WHERE keeps an observed disagreement from being downgraded
    #   and makes concurrent reports idempotent.
    def mark_replica_comparison_suspected!
      return false unless persisted?

      updated = self.class
        .where(self.class.primary_key => id, replica_comparison_state: :none)
        .update_all(replica_comparison_state: :suspected) == 1
      return false unless updated

      self.replica_comparison_state = :suspected
      clear_attribute_change(:replica_comparison_state)

      true
    end

    # @note Returns true only when this call took the comparison slot for the cooldown window.
    #   One atomic UPDATE, so concurrent verifications cannot both run a comparison.
    #   `force: true` ignores the cooldown, but still refuses while a comparison may be in flight,
    #   and it restarts the cooldown.
    def claim_replica_comparison!(force: false)
      return false unless persisted?

      now = Time.current
      window = force ? replica_comparison_in_flight_window : replica_comparison_cooldown
      claimed = self.class.where(self.class.primary_key => id)
        .where(replica_compared_at_due_condition(now, window))
        .update_all(replica_compared_at: now) == 1

      set_replica_compared_at_in_memory(now) if claimed

      claimed
    end

    # @note Longer than any comparison can run, since the Gitaly fast timeout bounds each of its Praefect calls.
    def replica_comparison_in_flight_window
      4 * ::Gitlab::GitalyClient.fast_timeout
    end

    # @note Judges the receiver's replica_compared_at, so call reload_replica_comparison! first for a fresh answer.
    def replica_comparison_in_flight?
      replica_compared_at.present? && replica_compared_at > Time.current - replica_comparison_in_flight_window
    end

    # @note Re-reads the comparison columns in one query, because a concurrent verification may have changed them.
    #   Leaves the receiver unchanged when the row no longer exists.
    def reload_replica_comparison!
      values = self.class.where(self.class.primary_key => id)
        .pick(:replica_comparison_state, :replica_comparison_incomplete_count, :replica_compared_at)
      return unless values

      self.replica_comparison_state, self.replica_comparison_incomplete_count, self.replica_compared_at = values
      clear_attribute_changes(%i[replica_comparison_state replica_comparison_incomplete_count replica_compared_at])

      nil
    end

    def record_replica_agreement!
      update_columns(replica_comparison_state: :none, replica_comparison_incomplete_count: 0)

      nil
    end

    def record_replica_disagreement!
      update_columns(replica_comparison_state: :disagreement, replica_comparison_incomplete_count: 0)

      nil
    end

    # @note Gives up after MAX_INCOMPLETE_REPLICA_COMPARISONS so a repository whose replicas
    #   never answer does not stay marked forever.
    def record_incomplete_replica_comparison!
      count = replica_comparison_incomplete_count.to_i + 1

      if count >= MAX_INCOMPLETE_REPLICA_COMPARISONS
        clear_replica_comparison!
      else
        update_columns(replica_comparison_incomplete_count: count)
      end

      nil
    end

    def clear_replica_comparison!
      update_columns(replica_comparison_state: :none, replica_comparison_incomplete_count: 0)

      nil
    end

    # @note Clears the mark only while the row is still suspected, and updates the receiver.
    #   Returns false when another process has recorded an outcome since this row was loaded.
    def clear_suspected_replica_comparison!
      return false unless persisted?

      cleared = self.class
        .where(self.class.primary_key => id, replica_comparison_state: :suspected)
        .update_all(replica_comparison_state: :none, replica_comparison_incomplete_count: 0) == 1
      return false unless cleared

      self.replica_comparison_state = :none
      self.replica_comparison_incomplete_count = 0
      clear_attribute_changes(%i[replica_comparison_state replica_comparison_incomplete_count])

      true
    end

    def replica_comparison_cooldown
      ::Gitlab::Geo.current_node.checksum_mismatch_self_heal_cooldown_minutes.minutes
    end

    # @note A disagreeing repository must not be retried before the cooldown ends, otherwise
    #   the retry would only defer again.
    override :before_verification_failed
    def before_verification_failed
      super

      floor_retry_at_to_replica_comparison_cooldown

      nil
    end

    private

    def replica_compared_at_due_condition(now, window)
      self.class.arel_table[:replica_compared_at].eq(nil)
        .or(self.class.arel_table[:replica_compared_at].lteq(now - window))
    end

    def set_replica_compared_at_in_memory(time)
      self.replica_compared_at = time
      clear_attribute_change(:replica_compared_at)

      nil
    end

    def floor_retry_at_to_replica_comparison_cooldown
      return unless replica_comparison_disagreement? && replica_compared_at
      return unless ::Gitlab::Geo.replica_checksum_comparison_enabled?

      earliest = replica_compared_at + replica_comparison_cooldown
      self.verification_retry_at = earliest if verification_retry_at.nil? || verification_retry_at < earliest

      nil
    end
  end
end
