---
title: Claude Fable 5.2 for business logic scanning (beta)
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed ]
stage: application_security_testing
documentation_link: "../../../user/application_security/business_logic_scanning/#configure-a-scan"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/641296
categories: [ SAST ]
level: secondary
---

You can now select Claude Fable 5.2 as the model for business logic scanning.
On GitLab.com, any Ultimate top-level group can select it in the **Business Logic Security Scan** model setting.
On GitLab Self-Managed instances where GitLab has turned on business logic scanning, an administrator selects it.

On 11 benchmark applications at the `standard` effort tier, Claude Fable 5.2 found 63% of seeded vulnerabilities, against 35% for Claude Sonnet 5.5.
Precision was about the same.
A whole-repository scan on Claude Fable 5.2 uses several times the credits of Claude Sonnet 5.5 and takes longer.
Claude Sonnet 5.5 stays the default.

Claude Fable 5.2 is subject to limited vendor-side data retention.
If you need zero data retention, use Claude Sonnet 5.5.
This feature is in [beta](../../../policy/development_stages_support.md#beta).
