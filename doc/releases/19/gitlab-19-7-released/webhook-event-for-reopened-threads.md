---
title: Get notified when a thread reopens
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/project/integrations/webhook_events/#merge-request-events"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261766
categories: [ Code Review Workflow ]
co_create: true
weight: 160
---

In previous versions of GitLab, a webhook fired when all threads on a merge request were resolved, but not when a thread became unresolved again.

Now GitLab also triggers a merge request webhook event when a thread becomes unresolved on a merge request that previously had all threads resolved. The payload shows the thread state only when the **All threads must be resolved** setting is turned on. Otherwise, use the merge requests API to check the thread state.

Thank you to [Oleksii Baranov](https://gitlab.com/olebaran) for this contribution ([MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261766)).
