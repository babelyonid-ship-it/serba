---
title: Other additions to the interface
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: verify
documentation_link: "../../../ci/jobs/job_logs/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261331
categories: [ Continuous Integration (CI) ]
co_create: true
weight: 180
---

This release includes small additions to the interface:

- OSC 8 terminal hyperlinks in CI/CD job logs now render as clickable links on the job page and in the full log viewer. Previously, the raw escape sequence garbled the link text. ([Daniel Ziegenberg](https://gitlab.com/ziegenberg), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261331))
- In the rich text editor, you can turn on the **Use Shift+Enter to insert a line break** preference, so <kbd>Shift</kbd>+<kbd>Enter</kbd> inserts a line break instead of starting a new paragraph. For more information, see [insert line breaks instead of new paragraphs](../../../user/profile/preferences.md#insert-line-breaks-instead-of-new-paragraphs). ([Daniel Ziegenberg](https://gitlab.com/ziegenberg), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/263387))
