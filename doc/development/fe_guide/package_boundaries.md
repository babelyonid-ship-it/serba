---
stage: none
group: unassigned
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Frontend package boundaries
---

Every top-level folder under `app/assets/javascripts` is a package. `config/dependency_cruiser.mjs`
enforces which packages may import which, so that shared code stays reusable and features stay
separable.

A package spans both editions. `app/assets/javascripts/ci/` and `ee/app/assets/javascripts/ci/` are
the same package, so EE code that imports its CE counterpart is internal to the package and allowed.

`config/frontend_packages.mjs` defines four kinds of packages.

| Kind | Members | May import | May be imported by |
| ---- | ------- | ---------- | ------------------ |
| Shared layer | The `SHARED_LAYER` list, such as `vue_shared`, `lib`, and `graphql_shared` | Other shared-layer packages only | Anything |
| Domain package | The `DOMAIN_PACKAGES` list, such as `vulnerability_management_domain` | Shared-layer packages only | Features and entrypoints |
| Feature | Every other folder, such as `ci`, `boards`, and `work_items` | Shared-layer packages, domain packages, and other features | Features and entrypoints |
| Entrypoint | The `ENTRYPOINTS` list: `pages` and `entrypoints` | Anything | Nothing |

## Rules

The rules below and in the Domains section enforce the table above. They run in CI through
`scripts/static-analysis`, and on `git push` through the `dependency-rules` hook in `lefthook.yml`.
dependency-cruiser does not read `#import` lines in `.graphql` files, so the rules do not check them.

`no-shared-layer-imports-from-features` stops a shared-layer package from importing feature code. A
shared-layer module can be imported from anywhere, so when it reaches into a feature, every consumer
of that module depends on that feature as well. The shared module then cannot be reused without the
feature, and neither can be extracted.

`no-imports-from-entrypoints` stops anything from importing an entrypoint. The `pages` folder
mirrors the Rails controller and action tree, and `entrypoints` holds webpack entry files. Both
exist to wire other packages together, so nothing depends on them.

## Domains

A domain package holds code that two or more features share, when those features belong to the
same product area. For example, several vulnerability management features use the same
components and utilities. That shared code lives in
`ee/app/assets/javascripts/vulnerability_management_domain/`.

Where to put code:

- One feature uses it: keep it in that feature's folder.
- Two or more features of the same domain use it: move it to the domain package.
- Features from different domains use it: it belongs in the shared layer. New files in
  `vue_shared` require approval from a code owner.

A domain package may import only from the shared layer, such as `vue_shared` or `lib`. It must not
import from any feature, including the features that use it. The
`domain-packages-import-shared-layer-only` rule enforces this.

The reason is that features import the domain package. If the domain package also imports a
feature, the dependencies go both ways:

- If `vulnerability_management_domain` imports from feature A, and feature A imports
  `vulnerability_management_domain`, the two depend on each other. You can't move or change one
  without the other.
- Feature B imports `vulnerability_management_domain` and so also pulls in feature A, even if
  feature B never uses feature A.

When a domain package imports only the shared layer, its dependencies go one way: features depend
on the domain package, and the domain package depends on nothing but the shared layer.

The shared layer must not import a domain package either. `no-shared-layer-imports-from-features`
checks that, because it treats a domain package as a feature.

Any feature can import a domain package. Which features belong to a domain is not checked yet.

The name of a domain package ends in `_domain`, so you can spot one in the folder tree.
`DOMAIN_PACKAGES` in `config/frontend_packages.mjs` lists every domain package.
`config/dependency_cruiser.mjs` fails before it checks any rule in these cases:

- An entry in `DOMAIN_PACKAGES` does not end in `_domain`.
- A folder that ends in `_domain` is not in `DOMAIN_PACKAGES`.

To add a domain package:

1. Add its name to `DOMAIN_PACKAGES`.
1. Create the folder when you move the first shared module into it.

## Fix a violation

To fix `no-shared-layer-imports-from-features`, move the value the shared module needs into the
shared layer, or move the module out of the shared layer and into the feature it belongs to. Prefer
the second option when the module is only used by one feature.
When only the features of one domain use the module, move it into the domain package, together with
the feature values it imports.

Check what the value means before you move it. A string that appears in two packages is not
necessarily the same concept, and merging two unrelated concepts into one shared constant couples
the packages that use them.

To fix `no-imports-from-entrypoints`, move the shared code out of `pages` into a package, then
import it from both the entrypoint and the other consumer.

To fix `domain-packages-import-shared-layer-only`, move the value into the domain package, or have
the feature pass it in, for example through props or slots.

## Baselines

Violations that already existed when a rule was introduced are listed in
`.dependency_cruiser_todo/`, one file per rule. Each entry names a single file, so the rules fail
only on new violations.

To see the real violation count, ignore the baselines. No CI job reports this number, so run it
yourself when you want it:

```shell
REVEAL_DEPS_TODO=1 yarn deps:check:all
```

After you fix violations, regenerate the affected list so the count goes down:

```shell
node scripts/frontend/generate_dependency_cruiser_todo.mjs no-shared-layer-imports-from-features
```

Run the script without an argument to regenerate every list. The script reads the rules from
`config/dependency_cruiser.mjs`, so a baseline cannot drift from the rule CI enforces.

## Add a file to `vue_shared`

Do not add new files to `app/assets/javascripts/vue_shared` or
`ee/app/assets/javascripts/vue_shared`. Put new code in the feature folder of the code that uses
it, for example `app/assets/javascripts/<feature>/components/`.

The `vue_shared` folder grew too large to manage. We are building a new package for shared
components that both the monolith and micro-frontends can use. We block new files here while we
clean up the folder.

`config/vue_shared_allowlist.txt` lists every file in `vue_shared` today, except Storybook stories
(`*.stories.js`). You can add a story next to any component without an exception.
`scripts/frontend/check_vue_shared_allowlist.mjs` runs in CI through `scripts/static-analysis`.
The script fails in these cases:

- A file in `vue_shared` is not on the allowlist.
- An entry on the allowlist no longer exists.

When you delete a file from `vue_shared` or move it out, remove its entry. To remove every entry
that no longer exists, run:

```shell
node scripts/frontend/check_vue_shared_allowlist.mjs --fix
```

The script only removes entries. It never adds them.

Every change to `config/vue_shared_allowlist.txt` requires approval from one of its code owners,
including a change that only removes entries. Code owner rules match whole files, not lines, so
a removed entry requires the same approval as an added entry.

If several features use a new file, ask a code owner of `config/vue_shared_allowlist.txt` whether
the file belongs in `vue_shared`.
If they agree, add the file:

1. Add the file path to `config/vue_shared_allowlist.txt`.
1. In the merge request description, list the features that use the file.
1. Ask a code owner of `config/vue_shared_allowlist.txt` in `#g-ui_platform` to approve the
   merge request.

## Move code out of the monolith

Some code is needed outside the monolith, by a micro-frontend, a LabBench module, or a
package in [`gitlab-org/frontend/toolkit`](https://gitlab.com/gitlab-org/frontend/toolkit). Use
this chart to decide whether that code moves to an npm package or stays in the monolith. The
decisions behind it are in the
[micro-frontend platform design document](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/mfe_platform/).

```mermaid
flowchart TB
    accTitle: Package or monolith decision chart
    accDescr: Decides whether frontend code is deleted, becomes a micro-frontend, stays in the monolith, joins an existing package, or needs a new package request.
    start([Code to share]) --> used{Is it used?}
    used -- No --> del[Delete it]
    used -- Yes --> surface{Is it a product<br/>surface that<br/>deploys on<br/>its own?}
    surface -- Yes --> mfe[MFE application,<br/>not a package]
    surface -- No --> coupled{Does it import<br/>feature code,<br/>ee_else_ce, or<br/>HAML data?}
    coupled -- Yes --> agnostic{Can it become<br/>feature- and<br/>edition-agnostic?}
    agnostic -- No --> feature[Stays in the<br/>feature that<br/>owns it]
    agnostic -- Yes,<br/>refactor first --> start
    coupled -- No --> consumer{Does a consumer<br/>outside the<br/>monolith exist<br/>or is one<br/>planned?}
    consumer -- No --> shared[Stays in the<br/>shared layer]
    consumer -- Yes --> existing{Does an<br/>existing<br/>package fit?}
    existing -- Generic UI --> ui["@gitlab/ui"]
    existing -- Pure<br/>function --> utils["@gitlab/<br/>frontend-utils"]
    existing -- Test<br/>plumbing --> tests["@gitlab/<br/>frontend-tests"]
    existing -- Config<br/>or CI --> config["@gitlab/<br/>frontend-config"]
    existing -- None --> together{Does it<br/>change together<br/>with another<br/>package?}
    together -- Yes --> fold[Add it to<br/>that package]
    together -- No --> ready{Stable API,<br/>named<br/>maintainers, and<br/>a six-month plan?}
    ready -- No --> shared
    ready -- Yes --> request[New package<br/>request]
```

Delete unused code before you look for a new home for it.

An npm package is built into the monolith and released with it. If a product surface must deploy
on its own, make it a micro-frontend application instead.

A package cannot use feature code, `ee_else_ce`, or data that HAML injects. If the code needs
them, first refactor it so that the monolith passes them in, for example through props or slots.
This can be a large refactor.

Keep the code in the monolith unless a consumer outside the monolith exists today or is planned.

If an existing package fits, contribute to it instead of creating a new one. The chart does not
cover GitLab-specific UI components yet. The Design System group still has to decide whether they
go in `@gitlab/ui` or a new package. Ask in `#g-ui_platform` before you request a package for one.

Code that changes with another package in most merge requests belongs in that package. Code that
changes on its own and has a stable API is a standalone package.

To request a new package, open a `New package request` work item in
`gitlab-org/frontend/toolkit`. The request lists the maintainers, the consumers, and the plan for
the next six months. For the steps, see the
[toolkit group page](https://gitlab.com/gitlab-org/frontend/toolkit).

## Check your changes

`yarn deps:check` accepts files or folders:

```shell
yarn deps:check app/assets/javascripts/vue_shared
```
