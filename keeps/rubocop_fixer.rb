# frozen_string_literal: true

require 'yaml'
require 'gitlab/housekeeper/gitlab_client'

require_relative 'helpers/rubocop_fixer/config_helper'
require_relative 'helpers/rubocop_fixer/autocorrector'
require_relative 'helpers/code_owner_approvers'
require_relative 'helpers/reviewer_roulette'

module Keeps
  class RubocopFixer < ::Gitlab::Housekeeper::Keep
    LIMIT_FIXES = 50
    RUBOCOP_TODO_DIR_PATTERN = ".rubocop_todo/**/*.yml"
    SKIPPED_COPS_FILE_PATH = 'keeps/rubocop_fixer_skipped_cops.yml'
    APPROVAL_RULES_ATTEMPTS = 7
    # GitLab waits this long after syncing the rules before it resets approvals.
    RULES_SYNC_SECONDS = 10
    REVIEWERS_DOC_URL = 'https://docs.gitlab.com/development/rubocop_development_guide/#automatically-fixing-rubocop-offenses'

    def recreate_when_closed?
      true
    end

    # @note Adds the fewest code owners who can approve the rules that no person reviewing the MR can approve. Bots
    #   don't merge, so they don't count, and stay as reviewers.
    def after_merge_request(change, merge_request)
      bots, people = merge_request['reviewers'].partition { |user| gitlab_client.bot?(user) }
      # GitLab resets approvals only after it syncs the rules.
      syncing = change.pushed && !change.approvals_reset

      reviewers = ::Keeps::Helpers::CodeOwnerApprovers.new(
        code_owner_rules(merge_request, syncing: syncing),
        available: ->(username) { roulette.reviewer_available?(username) },
        seed: change.identifiers.join,
        reviewing: people
      ).pick
      return if reviewers.empty?

      gitlab_client.update_merge_request_reviewers(
        target_project_id: merge_request['project_id'],
        iid: merge_request['iid'],
        reviewer_ids: (bots + people + reviewers).map { |user| user.fetch('id') }
      )
    end

    def each_identified_change
      each_allowed_rubocop_rule do |rule, rule_file_path, violating_files|
        logger.puts "RubopCop rule #{rule}"

        change = ::Gitlab::Housekeeper::Change.new
        change.identifiers = [self.class.name, rule]
        change.context = {
          rule: rule,
          rule_file_path: rule_file_path,
          violating_files: violating_files
        }
        yield(change)
      end
    end

    def make_change!(change)
      rule = change.context[:rule]
      rule_file_path = change.context[:rule_file_path]
      violating_files = change.context[:violating_files]

      fixed_files = autocorrector.fix(rule, rule_file_path, violating_files)
      return if fixed_files.nil?

      if fixed_files.any?
        change.title = "Fix #{fixed_files.count} rubocop violations for #{rule}"
        change.changed_files = [rule_file_path, *fixed_files]
        summary = "Fixes the #{fixed_files.count} violations for the rubocop rule `#{rule}` that were " \
          "previously excluded in `#{rule_file_path}`. The exclusions have now been removed."
      else
        change.title = "Skip #{rule} in RubocopFixer"
        change.changed_files = [SKIPPED_COPS_FILE_PATH]
        summary = "RuboCop couldn't fully fix any of the #{violating_files.count} files excluded in " \
          "`#{rule_file_path}`, so this adds `#{rule}` to `#{SKIPPED_COPS_FILE_PATH}`. Housekeeper stops " \
          "picking this cop once this MR merges. Autocorrect stays on for the cop, so new code still gets it."
      end

      change.labels = %w[backend type::maintenance maintenance::refactor]
      change.description = <<~MARKDOWN
        #{summary}

        ## Reviewers

        Housekeeper adds as reviewers the fewest available code owners who can approve this MR.
        To pick someone else, change the reviewers. Housekeeper keeps them, and adds code owners
        only for approval rules none of them can approve.
        See the [RuboCop development guide](#{REVIEWERS_DOC_URL}).

        ## Stopping this MR from being recreated

        This MR is regenerated on every run, so closing it will not prevent it from coming back.
        If you find this cop's autocorrect is not safe or not desirable, add `AutoCorrect: false`
        (or `SafeAutoCorrect: false`) under this cop in
        [`.rubocop.yml`](https://gitlab.com/gitlab-org/gitlab/-/blob/master/.rubocop.yml).
        Housekeeper will then stop recreating this MR on the next run.
      MARKDOWN

      change
    end

    private

    def skipped_cops
      @skipped_cops ||= ::Keeps::Helpers::RubocopFixer::FileHelper.new.skipped_cops(SKIPPED_COPS_FILE_PATH)
    end

    def config_helper
      @config_helper ||= ::Keeps::Helpers::RubocopFixer::ConfigHelper.new
    end

    def autocorrector
      @autocorrector ||= ::Keeps::Helpers::RubocopFixer::Autocorrector.new(
        logger: logger, batch_size: LIMIT_FIXES, skip_file: SKIPPED_COPS_FILE_PATH
      )
    end

    def roulette
      ::Keeps::Helpers::ReviewerRoulette.instance
    end

    def gitlab_client
      @gitlab_client ||= ::Gitlab::Housekeeper::GitlabClient.new
    end

    # @note GitLab syncs code owner rules in a background job after a push, usually within seconds but sometimes minutes
    #   later, and can write them one at a time, so retry for about a minute. While syncing, rules count only once two
    #   reads RULES_SYNC_SECONDS apart match. Rules missed this run, or an MR with no code owners yet, get the next run.
    def code_owner_rules(merge_request, syncing:)
      rules = []

      APPROVAL_RULES_ATTEMPTS.times do |attempt|
        sleep(syncing ? RULES_SYNC_SECONDS : 2**(attempt - 1)) if attempt > 0

        previous_rule_ids = rule_ids(rules)
        state = gitlab_client.approval_state(target_project_id: merge_request['project_id'], iid: merge_request['iid'])
        rules = Array(state['rules']).select { |rule| rule['rule_type'] == 'code_owner' }
        next if rules.empty?
        return rules if !syncing || rule_ids(rules) == previous_rule_ids
      end

      rules
    end

    def rule_ids(rules)
      rules.map { |rule| rule.fetch('id') }.sort
    end

    def each_allowed_rubocop_rule
      Dir.glob(RUBOCOP_TODO_DIR_PATTERN).each do |file|
        content = File.read(file)
        next unless content.include?('Cop supports --autocorrect')

        data = YAML.safe_load(content)

        # Assume one per file since that's how it is in gitlab-org/gitlab
        next unless data.keys.count == 1

        rule = data.keys[0]
        next unless config_helper.can_autocorrect?(rule)
        next if skipped_cops.include?(rule)

        violating_files = data[rule]['Exclude']
        next unless violating_files&.count&.positive?

        yield rule, file, violating_files
      end
    end
  end
end
