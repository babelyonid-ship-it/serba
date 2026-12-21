---
title: GitLab Secret Scanning now generally available
stage: application_security_testing
level: primary
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/application_security/secret_detection/gitlab_secret_scanner/"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/22416"
categories: [ Secret Detection ]
weight: 20
---

GitLab Secret Scanning, an alternative analyzer for pipeline secret detection, is now generally available.
It replaces the default analyzer and adds:

- Generic secret detection for passwords and other credentials that have no known format.
- Detection of secrets hidden in Base64 values.
- False positive reduction that drops placeholders, test data, and example values.
- Confidence levels: `high` (the default) for the fewest false positives,
  `low` for the widest coverage, or `medium` for a balance.
- Validity checks for 87 token types from 49 vendors, up from 21 types from 4 vendors.

GitLab Secret Scanning is opt-in.
To get started, see [turn on the analyzer](../../../user/application_security/secret_detection/gitlab_secret_scanner/_index.md#turn-on-the-analyzer).
Findings that both analyzers detect carry over.

Before you switch, review your ruleset customizations and merge request approval policies,
because new generic findings can block merge requests.

Share your feedback in [issue 647128](https://gitlab.com/gitlab-org/gitlab/-/work_items/647128).
