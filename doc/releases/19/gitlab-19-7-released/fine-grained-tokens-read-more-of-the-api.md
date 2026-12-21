---
title: Fine-grained tokens read more of the API
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../auth/tokens/fine_grained_access_tokens_graphql/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271098
categories: [ Permissions ]
co_create: true
weight: 110
---

In previous versions of GitLab, a fine-grained personal access token returned `null` for large parts of the GraphQL API, even when its permissions matched the resource. Pipeline execution details, work items, security policies, CI/CD Catalog resources, GitLab Duo Chat history, license and seat data, and dozens of other areas came back empty.

A fine-grained token can now read most data in these areas. Two related REST API bugs are also fixed: a fine-grained token can now read the test reports of a public pipeline, and an invalid page token for the branches API returns a clear error instead of a server error.

Thank you to [José M. Requena Plens](https://gitlab.com/jmrp) for these contributions ([MR 1](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271098), [MR 2](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271132), [MR 3](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273563), [MR 4](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273335), [MR 5](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273621), [MR 6](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273372), [MR 7](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273022), [MR 8](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272015), and 25 more merge requests).
