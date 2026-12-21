---
title: Separate CycloneDX component group and name
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../api/dependency_list_export/#create-a-dependency-list-export"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273648
categories: [ Software Composition Analysis ]
co_create: true
weight: 140
---

In previous versions of GitLab, a CycloneDX SBOM export merged a component's group into its name, so a Maven dependency exported as a single string with no separate group field. This broke downstream CycloneDX tooling that matches components by group and name.

Now you can choose to export the component group and name as separate fields when you create a dependency list export with the API. This option applies to SBOM and CycloneDX 1.6 JSON exports of projects and pipelines, but not groups. Existing exports are unchanged by default.

Thank you to [Harrison Peters](https://gitlab.com/hptrs) and [Bobby Nandigam](https://gitlab.com/bobby-nandigam) for this contribution ([MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273648)).
