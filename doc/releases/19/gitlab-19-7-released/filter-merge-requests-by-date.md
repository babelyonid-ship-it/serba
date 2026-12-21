---
title: Filter merge requests by date
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/project/merge_requests/#filter-the-list-of-merge-requests"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273921
categories: [ Code Review Workflow ]
co_create: true
weight: 130
---

In previous versions of GitLab, you couldn't filter the merge request list by created or updated date, even though the issue and work item lists already had these filters.

Now you can filter the merge request list by **Created date** or **Updated**, using on-or-after and before operators. When you export the filtered list as CSV, the export uses the same filters.

Thank you to [Radek Antoniuk](https://gitlab.com/rantoniuk) for this contribution ([MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273921)).
