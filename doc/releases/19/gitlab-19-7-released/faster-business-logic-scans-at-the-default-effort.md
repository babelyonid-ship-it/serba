---
title: Faster business logic scans at the default effort (beta)
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: application_security_testing
documentation_link: "../../../user/application_security/business_logic_scanning/#configure-a-scan"
work_item: https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/work_items/4308
categories: [ SAST ]
level: secondary
---

Business logic scanning uses an AI agent to find authorization flaws that pattern-based SAST misses.
A whole-repository scan at the default effort used to take about 10 minutes.

The default effort tier, `low`, now reviews fewer file groups.
On a 12-application benchmark, the new default took a median of about four minutes and used about a fifth of the credits.
It found about half as many seeded vulnerabilities, at the same precision.
The previous `low` and `standard` file group limits now apply to `standard` and `high`, and no tier reviews 400 file groups.
To scan more deeply, set the `BL_SCAN_EFFORT` CI/CD variable to `standard` or `high`.

The new default applied on December 8, 2026, with no configuration change.
This feature is in [beta](../../../policy/development_stages_support.md#beta).
