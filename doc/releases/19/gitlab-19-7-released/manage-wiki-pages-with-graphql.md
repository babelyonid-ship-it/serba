---
title: Manage wiki pages through GraphQL
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../api/graphql/reference/mutations/#wikipagecreate"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259259
categories: [ Wiki ]
co_create: true
weight: 150
---

In previous versions of GitLab, you could create, update, and delete wiki pages through the UI, Git, or the REST API, but not with GraphQL. Now you can do all three through the GraphQL API. These mutations are an experiment. Project wikis are available in all tiers, and group wikis require GitLab Premium or Ultimate.

Thank you to [Ashish Savaliya](https://gitlab.com/Ash3941) for this contribution ([MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259259)).
