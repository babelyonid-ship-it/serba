---
title: Find risky AI agent skills with Skill Analyzer
tier: [ Ultimate ]
offering: [ gitlab_com ]
stage: software_supply_chain_security
documentation_link: "../../../user/ai-governance/governance-dashboard/#most-vulnerable-skills"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/646671
categories: [ AI Governance ]
level: primary
weight: 50
---

Previously, you could not check whether AI agent skills were safe.
With this release, you can now use Skill Analyzer to find malicious and risky skills
in your groups and projects.

Skill Analyzer scans skill files after each successful default branch pipeline.
Scans do not consume GitLab Credits during the limited beta.
On the AI Governance dashboard, by **Most vulnerable skills**, you have the following:

- A count of open findings by severity
- A list of the highest-severity skills with their verdict
- A side panel with confidence scores and risk flags
- An option to open a merge request that deletes the skill
  by selecting **Request removal**

This feature is in limited beta.
To join, [request access](https://about.gitlab.com/early-access-preview/#form) or contact your GitLab account team.
Share your feedback in [issue 646671](https://gitlab.com/gitlab-org/gitlab/-/work_items/646671).
