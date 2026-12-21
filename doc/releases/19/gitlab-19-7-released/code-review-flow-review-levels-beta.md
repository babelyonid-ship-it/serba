---
title: Choose review levels for Code Review Flow (beta)
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/flows/foundational_flows/code_review/#review-level"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23598
categories: [ DAP Code Review ]
level: secondary
---

In previous versions of GitLab, Code Review Flow reviewed a typo fix and a cross-service refactor the same way.
Reviewers still traced the impact of risky changes by hand.

Now you can use review levels to match review depth, and spend, to each change's risk:

- Lite (default): the flat-priced review you already use, for routine changes.
- Standard (beta): a deeper review for high-risk changes. GitLab Duo follows the change
  past the diff into callers, file history, and related projects. Standard uses variable pricing.

For each instance, group, or project, choose the default level and whether Standard is allowed.
For a single merge request, select Standard from the dropdown list next to `@GitLabDuo`.

To use Standard reviews, [turn on experiment and beta features](../../../user/duo_agent_platform/turn_on_off.md#turn-on-beta-and-experimental-features).
