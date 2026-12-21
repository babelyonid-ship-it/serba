---
title: Auto model routing for GitLab Duo Developer
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed ]
stage: ai-powered
documentation_link: "../../../user/duo_agent_platform/model_selection#auto-model-routing-for-gitlab-duo-developer"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/24613
categories: [ Model Selection ]
level: secondary
---

With auto model routing, GitLab selects a model for each GitLab Duo Developer session
based on the complexity of the task.
Less complex tasks can run on smaller models, and more complex tasks can run on more capable models.

When auto model routing is turned on, **Auto** replaces the GitLab default model for GitLab Duo Developer.
If you select a specific model, GitLab uses only that model and does not route.

Each request is billed at the credit multiplier of the model that handles it.

This feature is an [experiment](../../../policy/development_stages_support.md#experiment).
