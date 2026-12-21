---
title: See how many vulnerabilities AI resolved
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_dashboard/#resolution-breakdown"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/22408
categories: [ Vulnerability Management ]
level: secondary
---

In previous versions of GitLab, you couldn't see what share of your vulnerability fixes AI delivered.

Now the [Resolution breakdown](../../../user/application_security/security_dashboard/_index.md#resolution-breakdown) chart
is available on project, group, and organization security dashboards.
It shows how many vulnerabilities were resolved in the last 30, 60, or 90 days, grouped by source.
A vulnerability counts as resolved by AI when a merged GitLab Duo Agent Platform merge request is linked to it.
Everything else, including manual fixes and automatic dependency updates, counts as Non-AI.
The chart counts vulnerabilities set to Resolved or no longer detected, and excludes dismissed vulnerabilities.

Watch the AI share change as you turn on automated triage and remediation.

On GitLab Self-Managed, chart data appears after an advanced search migration finishes.
