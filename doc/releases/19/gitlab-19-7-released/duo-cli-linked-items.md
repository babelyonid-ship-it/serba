---
title: Linked items in GitLab Duo CLI sessions
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/duo_agent_platform/sessions/#view-linked-items-for-a-session"
work_item: https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/work_items/3149
categories: [ Duo CLI ]
level: secondary
weight: 50
---

In previous versions of GitLab Duo CLI, to find the issues, merge requests, and comments that GitLab Duo created, you had to scroll back through the chat.
Now each session lists them in one place, in the terminal and in GitLab.
To see them in the terminal, run `/linked-items`, then select an item to open it in your browser.
The items appear in the **Linked items** section of the session details in GitLab.

Sessions link the items they create in GitLab Duo CLI 10.5.0 or later.
The `/linked-items` command requires GitLab Duo CLI 10.6.0 or later and GitLab 19.3 or later.
The **Linked items** section requires GitLab 19.4 or later.
Items that GitLab Duo creates with `glab` are linked only with `glab` 1.102.0 or later.
