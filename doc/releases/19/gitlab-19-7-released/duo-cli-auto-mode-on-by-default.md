---
title: Auto mode available by default in GitLab Duo
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_cli/use/#turn-auto-mode-on-or-off"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/639780
categories: [ Duo CLI, Duo Developer ]
level: secondary
weight: 50
---

Auto mode is available by default in the GitLab Duo CLI.
On GitLab.com, it is also available in GitLab Duo Developer sessions in VS Code and JetBrains IDEs.
In auto mode, GitLab Duo uses tools without asking first, so tasks rarely pause.
New sessions still start in build mode.

The upgrade changes an instance set to **Off by default** to **On by default**.
Then, groups set to **Off by default** inherit it, unless a group above is **On by default** or **Always off**.
Projects with auto mode off are turned on too, with the same exception.
To keep a group off, set it to **Always off** before you upgrade GitLab Self-Managed.
See the [upgrade notes](../../../update/versions/gitlab_19_changes.md#gitlab-duo-cli-auto-mode-on-by-default).

On GitLab Dedicated, auto mode stays **Off by default**.
