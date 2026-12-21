---
title: Customize automated triage and remediation profiles
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/configuration/security_configuration_profiles/#automated-triage-and-remediation-profile"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/24451
categories: [ Security Testing Configuration ]
level: secondary
---

In previous versions of GitLab, you could turn on automated triage and remediation for a group with one of three presets.
If Standard opened too many merge requests, or you wanted SAST resolution on demand only, you had to change it with the API.

Now you can create and edit custom
[automated triage and remediation profiles](../../../user/application_security/configuration/security_configuration_profiles.md#automated-triage-and-remediation-profile)
in the UI.
Start from any profile, then change each flow's settings, like severity, run mode, and CWE classes.
For dependency scanning auto-remediation, you can also set the upgrade policy, cooldown, open merge request limit, and where it runs.
Changes apply to every project that uses the profile.
