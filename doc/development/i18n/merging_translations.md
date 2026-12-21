---
stage: none
group: Localization
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Merging translations from Crowdin
---

The scheduled pipelines of
[crowdin-translation-sync](https://gitlab.com/gitlab-org/frontend/crowdin-translation-sync)
keep the GitLab UI translations in sync with Crowdin:

- The upload job runs every 6 hours. It uploads `locale/gitlab.pot` from the default branch
  to Crowdin, so newly added externalized strings reach the community of translators.
- The download job runs once a day on weekdays. It downloads the approved translations
  from Crowdin, and the [GitLab Crowdin Bot](https://gitlab.com/gitlab-crowdin-bot) opens
  a merge request that updates the `locale/<language>/gitlab.po` files and
  [`data/translation_levels.yml`](https://gitlab.com/gitlab-org/gitlab/-/blob/master/data/translation_levels.yml).
  The merge request comes from the `crowdin-sync` branch of the
  [`gitlab-crowdin-bot/gitlab`](https://gitlab.com/gitlab-crowdin-bot/gitlab) fork.

Check the [merge requests created by `gitlab-crowdin-bot`](https://gitlab.com/gitlab-org/gitlab/-/merge_requests?scope=all&state=opened&author_username=gitlab-crowdin-bot)
to see new and merged merge requests.

The pipeline creates one merge request at a time, and it does not open a new one while
one is open. To update the open merge request with the latest translations, select the
**Check this box to update MR with newest translations** checkbox in its description.

## Validation

The `test:gettext-lint` job of the download pipeline validates the downloaded
translations with the
[`PoLinter` class](https://gitlab.com/gitlab-org/frontend/crowdin-translation-sync/-/blob/main/lib/gitlab/i18n/po_linter.rb)
and writes the findings to `gitlab/po_linter.json`. Static analysis validates things
Crowdin doesn't do. If the linter finds any errors, they appear in the job log.

The `fix-lints` job then reads the findings:

1. For each finding that has an automatic fix, the job adds the fixed translation in
   Crowdin and approves it.
1. The job posts one comment on the open translation merge request. The comment lists
   the fixed strings and the strings that need a person, with the lint message for each
   string. On later runs, the job updates the same comment.

The fixes appear in the merge request at the next download from Crowdin.

The job never unapproves a translation. For a string that has no automatic fix, the
reviewer decides whether to correct or unapprove it in Crowdin, or runs
[`bin/resolve-lints.ts`](https://gitlab.com/gitlab-org/frontend/crowdin-translation-sync/-/blob/main/bin/resolve-lints.ts)
locally. For each finding, the script offers to apply the automatic fix, unapprove the
translation, or skip it. When it unapproves a translation, it also posts a comment in
Crowdin with the lint errors.

To unapprove a translation in Crowdin manually:

1. Sign in to Crowdin with the `gitlab-crowdin-bot` account.
1. Find the offending string.
1. Select **Current translation is wrong** to disapprove the translation for the specific target language.
1. Include the error message from the job log as a comment.

The unapproved translation is then excluded from the next download.

If the translation fails validation due to angle brackets (`<` or `>`),
it should be disapproved in Crowdin. Our strings must use [variables](externalization.md#html)
for HTML instead.

## Merging translations

After all translations are determined to be appropriate and the pipelines pass,
you can merge the translations into the default branch. The bot creates the merge
request with **Remove source branch** selected.

## Recreate the merge request

After the translation merge request is closed or merged, the next download creates a
new merge request. If the merge request contains failures that have been fixed on the
default branch, select the **Check this box to update MR with newest translations**
checkbox in its description. The next run recreates the `crowdin-sync` branch from the
default branch and updates the merge request.

## Translation levels

The translation level of a language is its approval progress in Crowdin, as a
percentage. The levels are stored in
[`data/translation_levels.yml`](https://gitlab.com/gitlab-org/gitlab/-/blob/master/data/translation_levels.yml).
Languages below `MINIMUM_TRANSLATION_LEVEL` in `lib/gitlab/i18n.rb` are not available
in the language selection dropdown list.

The daily download job in [crowdin-translation-sync](https://gitlab.com/gitlab-org/frontend/crowdin-translation-sync)
gets the levels from Crowdin and writes them to `data/translation_levels.yml`, in the
same merge request as the translations.
