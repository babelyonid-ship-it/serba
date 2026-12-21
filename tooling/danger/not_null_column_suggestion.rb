# frozen_string_literal: true

require_relative 'suggestion'

module Tooling
  module Danger
    class NotNullColumnSuggestion < Suggestion
      MATCH = %r{
        ^\+.*
        \#\s*rubocop\s*:\s*(?:disable|todo)\s+
        [\w/,\s]*
        Rails/NotNullColumn
      }x

      REPLACEMENT = nil
      DEFAULT_REMOVAL_DOCS_URL = 'https://docs.gitlab.com/development/migration_style_guide/#removing-the-column-default-for-non-nullable-columns'
      CONSTRAINT_DOCS_URL = 'https://docs.gitlab.com/development/database/not_null_constraints/#add-a-not-null-constraint-to-an-existing-column'

      SUGGESTION = <<~MESSAGE_MARKDOWN.freeze
        ⚠️ **`Rails/NotNullColumn` disabled**

        This migration adds a `NOT NULL` column without a default. PostgreSQL rejects that on every
        instance where the table already has rows, and the upgrade stops there. A table that is empty on
        GitLab.com can have rows on a self-managed instance and in the dump that
        `db:migrate:multi-version-upgrade` restores, so an empty table is not a reason to disable the rule.

        Instead, either:

        1. **Add a `default:`**, which PostgreSQL applies to the existing rows. If the column must not keep
           the default, [remove it in a post-deployment migration](#{DEFAULT_REMOVAL_DOCS_URL}).
        2. **Add the column as nullable**, backfill it, and add `NOT NULL` with `add_not_null_constraint`
           ([documented process](#{CONSTRAINT_DOCS_URL})).

        ----

        [Improve this message](https://gitlab.com/gitlab-org/gitlab/-/blob/master/tooling/danger/not_null_column_suggestion.rb)
        or [have feedback](https://gitlab.com/gitlab-org/gitlab/-/work_items/646800)?
      MESSAGE_MARKDOWN
    end
  end
end
