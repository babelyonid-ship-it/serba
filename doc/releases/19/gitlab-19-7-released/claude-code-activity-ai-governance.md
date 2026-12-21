---
title: Import Claude Code activity into AI Governance
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/ai-governance/anthropic-compliance-api"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/647298
categories: [ AI Governance ]
level: primary
---

Previously, you could not see Claude Code activity in AI Governance
unless each developer set up the GitLab CLI.
With this release, you can now import Claude Code activity from Claude Enterprise
directly through the Anthropic Compliance API.

A user with the Owner role for a top-level group can add an Anthropic Compliance Access Key.
GitLab then imports Claude Code sessions and transcripts and matches them to GitLab users.
Imported sessions appear on the AI Governance dashboard and in the **Audit log** tab,
next to your GitLab Duo Agent Platform activity.

This feature is in beta. Share your feedback in [issue 647298](https://gitlab.com/gitlab-org/gitlab/-/work_items/647298).
