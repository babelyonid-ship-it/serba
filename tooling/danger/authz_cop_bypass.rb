# frozen_string_literal: true

require 'digest'
require 'gitlab/dangerfiles/teammate'

require_relative 'suggestor'

module Tooling
  module Danger
    module AuthzCopBypass
      include ::Tooling::Danger::Suggestor

      # Matches an inline RuboCop disable/todo directive that names an Authorization
      # cop, for example a comment ending in `Gitlab/Authz/PermissionCheck -- reason`,
      # including the case where the authz cop is one of several cops in the list.
      #
      # The `Gitlab/Authz/*` cops (see rubocop/cop/gitlab/authz/) enforce the
      # permission-check rules. Disabling one is the deliberate bypass we want the
      # Authorization team to see, rather than every routine `can?` call.
      AUTHZ_COP_BYPASS = %r{#\s*rubocop\s*:\s*(?:disable|todo)\s+[\w/,\s]*Gitlab/Authz/}

      # Matches a `.rubocop_todo` file for an Authorization cop. GitLab splits the todo by
      # cop (see .rubocop_todo/gitlab/authz/), so the cop is encoded in the path and we can
      # flag a bypass without parsing the YAML.
      AUTHZ_TODO_FILE = %r{\A\.rubocop_todo/gitlab/authz/.+\.yml\z}

      # Matches an added `Exclude` entry in a todo file, for example `+    - 'app/foo.rb'`.
      # Excluding a file there silences the same authz cop as an inline disable.
      AUTHZ_TODO_EXCLUSION = %r{\A\+\s*-\s*['"]}

      # Matches a `todo: true` marker in `route_setting :authorization`, which defers granular
      # token authorization for a REST endpoint. The validator rejects any other value.
      GRANULAR_TOKEN_TODO = /\btodo:\s*true\b/

      # REST endpoints live here, and no other code under these paths passes a `todo:` key.
      REST_API_FILE = %r{\A(?:(?:ee/)?lib/api|ee/lib/ee/api|ee/lib/gitlab_subscriptions/api)/.+\.rb\z}

      # The authz cops, their specs and this rule's spec quote the directive as test data.
      EXCLUDED_PATHS = %r{\A(?:rubocop/cop/gitlab/authz/|spec/rubocop/cop/gitlab/authz/|spec/tooling/danger/)}

      APPROVERS_GROUP = 'gitlab-org/software-supply-chain-security/authorization/approvers'

      MR_COMMENT = <<~MARKDOWN
        ## Authorization review

        This merge request bypasses an Authorization check. It silences an Authorization RuboCop
        rule (`Gitlab/Authz/*`), inline (`# rubocop:disable`) or with a new `.rubocop_todo`
        exclusion, or it defers granular token authorization for a REST endpoint with a
        `route_setting :authorization` `todo:` marker:

        %<file_list>s

        These checks guard against coarse or unsafe permission checks, so bypassing one is
        worth a second look. Please confirm each bypass, and the reason it gives, is justified.

        %<accountable>s
      MARKDOWN

      ACCOUNTABLE_REVIEWER = '@%<username>s can you please review?'

      LINE_COMMENT = 'This silences a `Gitlab/Authz/*` RuboCop rule, so it needs an ~"authorization" review. ' \
        'See the Authorization review section of the Danger comment for who is reviewing it.'

      TODO_LINE_COMMENT = 'This `todo:` marker turns away every granular token until the endpoint gets a ' \
        'permission, so it needs an ~"authorization" review. Check that the reason for disabling ' \
        '`Gitlab/Authz/AvoidGranularTokenTodo` links to an open work item that tracks choosing the permission. ' \
        'See the Authorization review section of the Danger comment for who is reviewing it.'

      NO_ACCOUNTABLE_REVIEWER = 'No ~"authorization" approver is available right now. ' \
        "Please request a review from someone in @#{APPROVERS_GROUP}.".freeze

      def add_comment_for_authz_cop_bypass
        # The comment pings the Authorization team, so wait until the MR is ready for review.
        return if helper.draft_mr?

        files = changed_files_with_authz_bypass
        return if files.empty?

        # A new todo file is a new cop's existing offenses, not a bypass, so it gets no per-line comments.
        files.reject { |filename| new_todo_file?(filename) }.each { |filename| add_line_comments(filename) }

        reviewer = accountable_reviewer
        accountable = reviewer ? format(ACCOUNTABLE_REVIEWER, username: reviewer['username']) : NO_ACCOUNTABLE_REVIEWER
        markdown(format(MR_COMMENT, file_list: helper.markdown_list(files), accountable: accountable))
      end

      private

      # An approver who is already a reviewer stays accountable. Otherwise pick one, seeded
      # from the source branch so every pipeline picks the same person.
      def accountable_reviewer
        return unless helper.ci?

        approvers = authz_approvers.sort_by { |approver| approver['username'] }

        approvers.find { |approver| reviewer_usernames.include?(approver['username']) } ||
          approvers.shuffle(random: branch_random).find { |approver| available?(approver) }
      rescue StandardError => e
        warn("Failed to pick an ~\"authorization\" reviewer: #{e.message}")
        nil
      end

      def authz_approvers
        gitlab.api.group_members(APPROVERS_GROUP).auto_paginate
      end

      def reviewer_usernames
        helper.mr_reviewers.map { |reviewer| reviewer['username'] }
      end

      def available?(approver)
        return false if approver['username'] == helper.mr_author

        !!Gitlab::Dangerfiles::Teammate.find_member(approver['username'])&.available
      end

      def branch_random
        Random.new(Digest::SHA256.hexdigest(helper.mr_source_branch).to_i(16))
      end

      def changed_files_with_authz_bypass
        helper.all_changed_files.select do |filename|
          bypass_patterns(filename).keys.any? { |pattern| added_line?(filename, pattern) }
        end
      end

      # Maps each pattern that counts as a bypass in this file to the options of its line comment.
      def bypass_patterns(filename)
        return {} if filename.match?(EXCLUDED_PATHS)

        if filename.match?(REST_API_FILE)
          # A marker usually disables AvoidGranularTokenTodo on the same line, which gets the todo comment only.
          {
            AUTHZ_COP_BYPASS => { comment_text: LINE_COMMENT, exclude: 'todo:' },
            GRANULAR_TOKEN_TODO => { comment_text: TODO_LINE_COMMENT }
          }
        elsif filename.end_with?('.rb')
          { AUTHZ_COP_BYPASS => { comment_text: LINE_COMMENT } }
        elsif filename.match?(AUTHZ_TODO_FILE)
          { AUTHZ_TODO_EXCLUSION => { comment_text: LINE_COMMENT } }
        else
          {}
        end
      end

      def new_todo_file?(filename)
        filename.match?(AUTHZ_TODO_FILE) && helper.added_files.include?(filename)
      end

      def add_line_comments(filename)
        bypass_patterns(filename).each do |pattern, options|
          add_suggestion(filename: filename, regex: pattern, **options)
        end
      end

      def added_line?(filename, pattern)
        helper.changed_lines(filename).any? do |line|
          line.start_with?('+') && line.match?(pattern)
        end
      end
    end
  end
end
