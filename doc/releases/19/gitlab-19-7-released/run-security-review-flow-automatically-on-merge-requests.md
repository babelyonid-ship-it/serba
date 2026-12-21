---
title: Run Security Review Flow automatically on merge requests (beta)
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: application_security_testing
documentation_link: "../../../user/application_security/security_review/#review-merge-requests-automatically"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/602320
categories: [ SAST ]
level: secondary
---

Security Review Flow posts business logic vulnerabilities, such as missing authorization checks, as review threads on the merge request.
Before GitLab 19.6, someone had to assign the flow as a reviewer on every merge request.

Now you can apply the GitLab-provided **Security Review** profile to a project or group.
With the profile applied, the flow reviews merge requests when they are created or marked as ready, with no reviewer to assign.
The profile runs Security Review Flow instead of the business logic scan.
Findings appear only as review threads, not in the merge request security widget.

Automatic reviews are billed to the namespace's GitLab Credits.
This feature is in [beta](../../../policy/development_stages_support.md#beta).
