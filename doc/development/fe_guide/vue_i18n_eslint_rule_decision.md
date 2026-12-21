---
stage: none
group: unassigned
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Decision record for the Vue single-use i18n ESLint rule
---

## Status and context

This record is retrospective. [Issue 632800](https://gitlab.com/gitlab-org/gitlab/-/work_items/632800)
asked for a specification of an ESLint rule that prefers inline translations in Vue components
and keeps the documented exceptions. The rule shipped before this record was written, in
[merge request 268880](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268880).
The record describes what shipped, compares it with the issue text, and lists the gaps.

The rule, its registration, its `error` setting, and its grace period entry exist on the default branch.
The rule's todo baseline was cleared by inlining the existing offenders, so no baseline file
remains. The scope of [issue 632801](https://gitlab.com/gitlab-org/gitlab/-/work_items/632801)
(implement the rule) and [issue 632802](https://gitlab.com/gitlab-org/gitlab/-/work_items/632802)
(enable the rule and baseline offenders) appear delivered, except for one criterion. Issue 632801
requires that no unsafe autofix is offered. The `usedOnce` fix deletes the key, which breaks
readers in other files (see [Autofix and suggestion safety](#autofix-and-suggestion-safety)).
The issue owner should decide whether to re-scope or close them.
[Issue 632803](https://gitlab.com/gitlab-org/gitlab/-/work_items/632803) (user-facing documentation)
remains. [Issue 639180](https://gitlab.com/gitlab-org/gitlab/-/work_items/639180) listed
known gaps in the rule. It is closed, and the gaps remain, so no open issue tracks them.

For the guidance that the rule enforces, see
[Vue single-file components](../i18n/externalization.md#vue-single-file-components).
This page does not repeat it.

## Rule location, name, and delivery

- Name: `local-rules/vue-no-single-use-i18n-keys`.
- Source: `tooling/eslint-config/eslint-local-rules/vue_no_single_use_i18n_keys.mjs`.
- Spec: `spec/tooling/frontend/eslint-config/eslint-local-rules/vue_no_single_use_i18n_keys_spec.mjs`.
- Setting: `error` in `eslint.config.mjs`, and listed in `.eslint_todo/grace_period_rules.txt`.

The rule is a local rule and not part of `@gitlab/eslint-plugin`. It encodes a GitLab-specific
guideline, matches the other local Vue rules, and needs no package release.

## Detection boundaries

The rule analyzes a literal `i18n: { ... }` object on the default export of a single-file
component. It walks the script and the template, counts reads of `$options.i18n.<key>`, and
reports after both are walked. Detection is per entry, so a block that mixes reused and
single-use entries is handled entry by entry.

| Read in the component | Classification | Effect |
| --------------------- | -------------- | ------ |
| `$options.i18n.title`, `this.$options.i18n.title`, `$options.i18n?.title` | Plain | Counted, in the template or in the script. |
| `$options.i18n.labels[status]`, `$options.i18n.a.b`, `$options.i18n.title.toUpperCase()` | Indexed or accessed further | Key is exempt, even when it is read once. |
| `$options.i18n.count(n)` | Called | Key is exempt. |
| `$options.i18n[key]`, `const { a } = $options.i18n`, `const { i18n } = $options`, `:i18n="$options.i18n"` | Uncountable | The whole file is skipped. |

For each entry that is not exempt:

- Zero reads: the rule reports `unused`, whatever the value.
- Exactly one read and a value that is a `__`, `s__`, `n__`, or `sprintf` call: the rule
  reports `usedOnce`.
- Two or more reads: the rule does not report. This reuse allowance keeps synchronized strings.
- A single read of a value that is not one of those calls, such as `sanitize(...)`, an array,
  or an object: the rule does not report.

## Unknown and dynamic usage

The rule is conservative, so it avoids false positives. Any read it cannot count skips the
whole file. Keys read through an index or a call are skipped individually. A constant or
imported `i18n` value (`i18n: I18N`), a shorthand property, and a renamed option are not
analyzed.

## Exception handling

| Documented exception | Shipped behavior |
| -------------------- | ---------------- |
| Reuse that must stay synchronized | Two or more reads, in the template or the script, are never reported. |
| Processing such as `sanitize()` | A value that is not a `__`, `s__`, `n__`, or `sprintf` call is never reported as `usedOnce`. |
| Lookup maps and plural functions | Indexed and called reads exempt the key. |
| Sharing between components | Not detected, because the rule analyzes only the component file. Unread entries get a suggestion and never a fix. Entries read once get a fix that deletes the key, unless a disable comment keeps them. |

The shipped rule differs from issues 632800 and 632801 in these ways:

- Issue 632800 lists "script reuse" as a case to define. This record reads it as any reference in
  the script. The shipped rule counts reads, so a key read exactly once is reported even when
  the read is in a method. Whether a key read once in the script should be exempt is an open
  product decision.
- Issue 632800 asks for diagnostic wording with a style-guide link. The messages link to the
  externalization guide (see [Diagnostic wording](#diagnostic-wording)).
- Issue 632801 asks for no unsafe autofix. The `usedOnce` fix deletes the key, which is unsafe
  for readers in other files unless a disable comment is added first.

### Disable comments

An entry that another module reads must keep its key. Examples are a static read of an
imported component as `Component.i18n.<key>`, and a read of `this.$options.i18n.<key>` in a
mixin or an `extends` base. Add a disable comment with a justification:

```javascript
export default {
  i18n: {
    // eslint-disable-next-line local-rules/vue-no-single-use-i18n-keys -- shared with sibling
    title: s__('Plan|Title'),
  },
};
```

Add the comment before you apply or accept the autofix, because the rule analyzes only the
component file and does not detect readers in other files.

## Diagnostic wording

Both messages link to
`https://docs.gitlab.com/development/i18n/externalization/#vue-single-file-components`.
That section lists the exceptions. The style guide section
[Translated strings](style/vue.md#translated-strings) only points to it, so the rule does not
link there.

- `usedOnce`: "`i18n.{{key}}` is used once. Put the translation call where it is used, for
  example as `s__('Context|Text')` in the template."
- `unused`: "`i18n.{{key}}` is not read in this component. Remove it, unless another module
  reads it as `Component.i18n.{{key}}`."
- `removeKey` (suggestion): "Remove `i18n.{{key}}`."

## Autofix and suggestion safety

The first plan for this rule had no autofix. The shipped rule has a narrow one:

- `usedOnce` is fixed only for `__`, `s__`, and `n__` calls with literal arguments. The fix
  is skipped when the value text contains the quote of the enclosing directive attribute.
  Values that use `sprintf` or non-literal arguments get no fix.
- `unused` gets a suggestion only, never a fix.

The `usedOnce` fix does two things. It replaces the read with the call text, and it deletes
the key from `i18n`. If the key was the only one, it removes the whole `i18n` option. The
translation string and its arguments do not change, so the fix preserves semantics for
readers inside the same component.

The rule does not detect readers in other files. A mixin or an `extends` base that reads
`this.$options.i18n.<key>`, or another module that reads `Component.i18n.<key>`, breaks
silently when the fix deletes the key. Only the `unused` message mentions this risk today.

Mitigations are limited:

- The author or reviewer must check for outside readers and add the disable comment first.
- Existing offenders were fixed by deliberate inlining work, and the merge request diff shows
  the key deletion for review.

## Fixture matrix

Each row maps to a case in the spec file.

| ID | Scenario | Exception covered | Outcome | Spec case |
| --- | -------- | ----------------- | ------- | --------- |
| F1 | Template read once | None | Invalid, auto-fixed, key deleted | Read in an attribute, and a mixed block |
| F2 | Template read twice | Synchronized reuse | Valid | "A key read twice may stay" |
| F3 | Script read once | None | Invalid, auto-fixed, key deleted | "Read in the script. The only key goes" |
| F4 | Template read and script read | Synchronized reuse | Valid | "Read in the template and in the script" |
| F5 | Mixed block: a reused key and a single-use key | Mixed blocks | Only the single-use key is reported | First invalid case, `title` and `body` |
| F6 | Mixed block: a `sanitize()` entry and a plain entry, each read once | Processing | Only the plain entry is reported and fixed | "A processed entry read once stays, a plain entry read once is flagged next to it" |
| F7 | Script read once next to a template read of another key | Mixed blocks | Only the single-read key is reported | "A single script read is flagged next to a template read of another key" |
| F8 | Lookup map `labels[status]` | Lookup maps | Valid | "Lookup maps are indexed at runtime" |
| F9 | Plural function `count(n)` | Lookup maps and plural functions | Valid | "Plural functions are called with a count" |
| F10 | `sanitize()` or array value read once | Processing | Valid | "Processed strings and arrays read once" |
| F11 | Unread key | None | Invalid, suggestion only | "Unread keys get a suggestion, not a fix" |
| F12 | `$options.i18n[key]`, destructuring, or passing the object whole | Unknown usage | Valid, file skipped | The dynamic, destructuring, and passed-whole cases |
| F13 | `i18n: I18N` | Sharing between components | Valid, not analyzed | "Not an object literal" |
| F14 | `eslint-disable-next-line` on an entry | Sharing between components | Valid | "A disable comment keeps an entry that another module reads as `Component.i18n.<key>`" |
| F15 | Quote clash, `sprintf`, or non-literal arguments | None | Invalid, no fix for the affected key | The two "Not fixed" cases, and `sprintf` next to a fixed `n__` key |
| F16 | Another module reads `Component.i18n.title`, no disable comment | Sharing between components | Limitation: invalid, fixed, key deleted | "Limitation: the fix deletes a key that another module reads as `Component.i18n.<key>`" |

F16 documents that the disable comment is the only escape hatch. It is not a claim that the
fix is safe.

## Known gaps and follow-ups

Gaps from issue 639180:

- `i18n: CONST` and shorthand properties are not analyzed.
- Renamed options such as `translations` are not analyzed.
- Components in `.js` files are not analyzed.
- Uncountable reads skip the whole file.
- A key that is ever indexed, called, or accessed further, such as `$options.i18n.title.toUpperCase()`, is exempt.

Follow-ups, not part of this record:

- Decide whether the `usedOnce` message should also warn about readers outside the component.
- Decide whether a key read exactly once in the script should be exempt.
- Reopen issue 639180 or open a new issue for the gaps, or accept them.
- Re-scope or close issues 632801 and 632802.
- Write the user-facing documentation in issue 632803.
