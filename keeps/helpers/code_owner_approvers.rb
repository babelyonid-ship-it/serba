# frozen_string_literal: true

require 'active_support/core_ext/enumerable'
require 'openssl'

module Keeps
  module Helpers
    # Picks the fewest busy users, then the fewest users, who satisfy every code owner approval rule of a merge request.
    # A rule uses only its available approvers, unless it has too few of them. A busy user picked for one rule counts
    # on every rule they can approve.
    class CodeOwnerApprovers
      # @param rules [Array<Hash>] rules from the approval_state API
      # @param available [#call] takes a username, returns whether that user is available
      # @param seed [String] spreads picks across equally good users, and keeps them stable between runs
      # @note Users in `reviewing` already review the MR, so they count toward the rules they can approve.
      def initialize(rules, available:, seed:, reviewing: [])
        @available = available
        @availability = {}
        @seed = seed
        @reviewing_ids = reviewing.map { |user| user.fetch('id') }
        # Rules with the fewest spare available approvers go first, so a too-low busy limit fails early.
        pools = rules.filter_map { |rule| pool_for(rule) }.sort_by { |pool| pool[:spare] }
        @needs = pools.map { |pool| [pool[:need], pool[:users].size].min }
        @eligible_ids = pools.map { |pool| pool.fetch(:eligible_ids) }
        @groups = groups_for(pools.map { |pool| pool.fetch(:users) })
      end

      # @return [Array<Hash>] the picked users from `eligible_approvers`, with `id` and `username`
      def pick
        # Needs are capped at each rule's pool size, so the largest size always finds a set.
        (0..needs.sum).lazy
          .flat_map { |busy_limit| (0..needs.sum).map { |size| [size, busy_limit] } }
          .filter_map { |size, busy_limit| search(needs, [], size, busy_limit) }
          .first
      end

      private

      attr_reader :available, :availability, :seed, :reviewing_ids, :needs, :eligible_ids, :groups

      def pool_for(rule)
        return if rule['approved']

        eligible = Array(rule['eligible_approvers'])
        approved_ids = Array(rule['approved_by']).map { |user| user.fetch('id') }
        covered_ids = approved_ids | (eligible.map { |user| user.fetch('id') } & reviewing_ids)
        need = rule['approvals_required'].to_i - covered_ids.size
        return unless need > 0

        users = eligible.reject { |user| covered_ids.include?(user['id']) }
        available_users = users.select { |user| available?(user) }
        pool = available_users.size >= need ? available_users : users
        return if pool.empty?

        {
          users: pool,
          need: need,
          spare: available_users.size - need,
          eligible_ids: users.map { |user| user.fetch('id') }
        }
      end

      # @note Users who can approve the same rules are interchangeable, so the search only branches per group.
      def groups_for(pools)
        pools.flatten.uniq { |user| user['id'] }
          .group_by { |user| eligible_ids.each_index.select { |index| eligible_ids[index].include?(user['id']) } }
          .map { |rule_indexes, users| [rule_indexes, users.sort_by { |user| order(user) }] }
          .sort_by { |rule_indexes, _| -rule_indexes.size }
      end

      # @note Each pick lowers a rule's need by at most one, so a branch that can't meet the largest need stops early.
      #   Picks for the same rule are taken in group order, so no set of groups is tried twice.
      def search(remaining_needs, picked, size, busy_limit, last_rule_index = nil, last_group_index = 0)
        rule_index = remaining_needs.index(&:positive?)
        return picked if rule_index.nil?
        return if size - picked.size < remaining_needs.max

        first_group_index = rule_index == last_rule_index ? last_group_index : 0

        groups.each_with_index.lazy.filter_map do |(rule_indexes, users), group_index|
          next if group_index < first_group_index || rule_indexes.exclude?(rule_index)

          user = users.find { |candidate| picked.exclude?(candidate) }
          next unless user
          next if over_busy_limit?(user, picked, busy_limit)

          next_needs = remaining_needs.each_with_index.map do |need, index|
            rule_indexes.include?(index) ? need - 1 : need
          end
          search(next_needs, picked + [user], size, busy_limit, rule_index, group_index)
        end.first
      end

      def over_busy_limit?(user, picked, busy_limit)
        !available?(user) && picked.count { |pick| !available?(pick) } >= busy_limit
      end

      def order(user)
        [available?(user) ? 0 : 1, OpenSSL::Digest::SHA256.hexdigest("#{seed}:#{user['username']}")]
      end

      def available?(user)
        availability.fetch(user['username']) do |username|
          availability[username] = available.call(username)
        end
      end
    end
  end
end
