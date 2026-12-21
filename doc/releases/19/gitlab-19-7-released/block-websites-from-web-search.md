---
title: Block websites from GitLab Duo web search
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_chat/agentic_chat/#block-domains-for-web-search"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/604066
categories: [ Web Chat ]
level: secondary
weight: 50
---

In previous versions of GitLab, you could turn web search in GitLab Duo Agentic Chat on or off.
You couldn't exclude sites you don't trust or don't want used as sources.

Now, you can block up to 100 domains that Chat doesn't search or read when web search is on.
Blocking a domain also blocks its subdomains, so `example.com` also blocks `docs.example.com`.

On GitLab.com, a group Owner manages the list for the top-level group.
On GitLab Self-Managed and GitLab Dedicated, an administrator manages it for the instance.
Each change to the list creates an audit event.
