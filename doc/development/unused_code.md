---
stage: none
group: unassigned
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Unused code detection with Keela
---

[Keela](https://github.com/kerrizor/keela) finds methods, scopes, constants,
delegations, attributes, and view partials that nothing in the application calls.
It fails your merge request when your change leaves unused code behind, so dead
code doesn't accumulate behind passing specs.

Keela runs:

- In CI, as part of the `static-analysis` job (EE only).
- Locally, as the `unused-code-linter` Lefthook pre-push check, when you change
  `.rb`, `.haml`, `.erb`, `.builder`, or `.rake` files in `app/`, `config/`, `lib/`,
  `domains/`, or their `ee/` counterparts.

To run it yourself:

```shell
bundle exec keela --type all,partials
```

## How Keela detects unused code

Keela searches for each definition's name anywhere in the files it scans. If the name
appears nowhere except the definition itself, the definition is unused.

Specs don't count as usage. A method that only its own spec calls is still unused,
and you can delete it together with that spec.

Configuration is in `.keela/config.yml`. It sets which directories Keela scans and
where each strategy searches for definitions.

## The baseline and exclusion files

| File                              | Contains                                                       | When it changes |
|:----------------------------------|:---------------------------------------------------------------|:----------------|
| `scripts/lint/keela_baseline.yml` | Code that was already unused when Keela was added.             | Shrinks as people remove that code. |
| `scripts/lint/keela_excluded.yml` | Code Keela flags, but that is in use. Each entry has a reason. | You add an entry when Keela can't detect how your code is called. |

Keela compares what it finds against the baseline. Code in the baseline doesn't fail
the check, and anything new does.

## Fix a failing check

Keela fails for three reasons. Each prints a message and the entries to change.

### Your change left code unused

```plaintext
We have detected 1 newly unused methods.

Please remove these methods, or if in use, add to scripts/lint/keela_excluded.yml.
```

This happens when you add code that nothing calls, or when you remove the last
caller of existing code. If you removed the last caller, delete the code that is
now unused.

If you added the code, check whether it is needed. Maybe a later merge request is the first
to call it. If so, add the call in this merge request, or move the definition to the
later one.

If the code is called in a way Keela can't detect, add it to
`scripts/lint/keela_excluded.yml` under the strategy name. Keela prints an entry you
can paste in. Replace `REASON` with how the code is called:

```yaml
attributes:
  app/models/commit.rb:
    - redacted_description_html: Setter is called dynamically by Banzai::ObjectRenderer#render through __send__
```

Common reasons Keela can't detect a call:

- The name is built at runtime, for example with `__send__("redacted_#{attribute}_html=")`.
- Ruby or Rails calls it implicitly, for example `respond_to_missing?` or an
  overridden ActiveRecord internal method.
- A file type Keela doesn't scan references it, for example the embedded Ruby in
  `config/mail_room.yml`. Keela scans `.rb`, `.haml`, `.erb`, `.builder`, and `.rake`
  files.

Do not add new unused code to the baseline. The baseline only shrinks.

### Code in the baseline is no longer unused

```plaintext
It appears you have removed unused methods. Thank you!

Please update keela_baseline.yml and remove entries for these methods.
```

This happens when you delete code that is in the baseline, or when you start calling
it. Either way, the fix is the same.

Delete the listed entries from `scripts/lint/keela_baseline.yml`. If you removed the
last entry for a file, delete the file's key too.

You can also regenerate the baseline:

```shell
bundle exec keela --type all,partials --update-baseline
```

Before you commit, check the diff of `scripts/lint/keela_baseline.yml`. It should only
remove lines. `--update-baseline` also adds any new unused code to the baseline,
which hides it instead of fixing it.

### You removed code that is in the exclusions file

```plaintext
We have detected 1 stale methods exclusion(s).

Their definitions no longer exist; remove them from scripts/lint/keela_excluded.yml.
```

Delete the listed entries from `scripts/lint/keela_excluded.yml`.

To check the whole exclusions file for stale entries, run:

```shell
bundle exec keela --type all,partials --test-exclusions
```

## Remove unused code from the baseline

The baseline is a list of code you can delete. To pick something to remove:

1. Choose an entry in `scripts/lint/keela_baseline.yml`.
1. Search the whole repository for the name, including specs, `ee/`, YAML, and
   JavaScript. Look for dynamic calls that build the name from parts.
1. Delete the definition and any specs that only test it.
1. Delete the entry from the baseline.
1. Run `bundle exec keela --type all,partials` to confirm the check passes.

If the search shows the code is in use, move the entry from the baseline to
`scripts/lint/keela_excluded.yml` and add the reason.
