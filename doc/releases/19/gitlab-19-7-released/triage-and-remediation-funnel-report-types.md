---
title: Triage and remediation funnel for dependency scanning and secret detection
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated, gitlab_dedicated_for_government ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_dashboard/#triage-and-remediation-funnel"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23692
categories: [ Vulnerability Management ]
level: secondary
---

In previous versions of GitLab, the triage and remediation funnel on the security dashboard covered SAST only.
You couldn't see how dependency scanning or secret detection vulnerabilities moved from detection to fix.

Now the funnel on project and group security dashboards covers three report types.
Select **SAST**, **Dependency Scanning**, or **Secret Detection** to switch between them.

- Dependency scanning shows detected vulnerabilities, those with auto-remediation merge requests, and those fixed by a merged auto-remediation merge request.
- Secret detection shows detected secrets, true positives from secret false positive detection, and resolved true positives.

Use the funnel to see where triage and remediation stall for each scanner, and which features to turn on next.
