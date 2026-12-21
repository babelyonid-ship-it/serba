---
title: Limits for project, group, and pipeline schedule variables
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: verify
documentation_link: "../../../administration/cicd/limits/#limit-cicd-variable-values"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/270929
categories: [ Pipeline Composition ]
level: secondary
weight: 50
---

The [CI/CD variable value size limits](../../../administration/cicd/limits.md#limit-cicd-variable-values)
now cover project, group, and pipeline schedule variables, as well as pipeline and job variables.
Size limits you already set apply to these variables too.

You can also set new count limits in the **Admin** area or with the [plan limits API](../../../api/plan_limits.md):

- [Maximum number of CI/CD variables in a project or group](../../../administration/cicd/limits.md#count-limits-per-plan)
- [Maximum number of variables in a single pipeline schedule](../../../administration/cicd/limits.md#limit-pipeline-schedule-variables)

These limits help keep your CI/CD infrastructure stable.
Existing variables keep working.

New limits are not set by default for GitLab Self-Managed and GitLab Dedicated.
On GitLab.com, the limits are:

- 1,000 variables per project or group
- 1,200 variables per pipeline schedule
- 128 KiB per value, or 1 MiB for file type variables
