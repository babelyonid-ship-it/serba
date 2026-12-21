---
title: Use GitLab Duo CLI in ACP clients (Experiment)
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_cli/use/#use-the-gitlab-duo-cli-in-an-acp-client"
work_item: https://gitlab.com/groups/gitlab-org/editor-extensions/-/work_items/240
categories: [ Duo CLI ]
level: secondary
weight: 50
---

Previously, you couldn't chat with GitLab Duo in editors that have no GitLab extension, like Zed.
In JetBrains IDEs, GitLab Duo wasn't available as an agent in the JetBrains AI Assistant interface.
Now you can chat with GitLab Duo in editors that support the Agent Client Protocol (ACP),
such as Zed and JetBrains IDEs.
The GitLab Duo CLI runs as an experimental agent in your editor's own interface,
with build mode and plan mode.

To use GitLab Duo in an ACP client, install GitLab Duo CLI 10.5.0 or later as a standalone tool.
