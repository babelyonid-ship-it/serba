---
title: Guided GitLab Duo setup for groups
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/turn_on_off"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23651
categories: [ DAP Adoption ]
level: secondary
weight: 50
---

In previous versions of GitLab, the settings for GitLab Duo agents and flows
were spread across separate checkboxes and sections of the group settings.

Now, the group settings walk you through setup in four steps:
GitLab Duo, Agent Platform, Agents, and Flow execution.

In the new setup:

- Each step shows its status.
- Checks, like the group runner check, appear in the step they belong to.
- Every setting appears once.
- Subgroups show what they inherit from the top-level group,
  and settings that the top-level group controls are locked.

On GitLab.com, the Agents step also changes for top-level groups:

- Turning off agents turns off every foundational agent,
  including agents you turned on individually.
- Foundational agents that GitLab releases after you save your settings
  stay off until you turn them on.
