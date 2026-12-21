---
title: Track triage and remediation cost and coverage
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_inventory/#capabilities-enabled"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/640166
categories: [ Security Testing Configuration ]
level: secondary
---

Most automated triage and remediation flows consume GitLab Credits, and consumption scales with the number of findings.
In previous versions of GitLab, you couldn't see what a preset would cost before you applied it.
The security inventory showed flow status project by project, with no summary of coverage across the group.

Now the [triage and remediation wizard](../../../user/application_security/configuration/security_configuration_profiles.md#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard)
shows the estimated monthly credits, based on recent findings, before you apply.
After you apply, [**Capabilities enabled**](../../../user/application_security/security_inventory/_index.md#capabilities-enabled)
in the security inventory counts projects with and without automated triage and remediation.
Select a row to filter the inventory, or select **View configuration** to open the Automated Triage and Remediation tab.
