---
title: GraphQLによるWikiページの管理
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../api/graphql/reference/mutations/#wikipagecreate"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259259
categories: [ Wiki ]
co_create: true
weight: 150
---

以前のバージョンのGitLabでは、WikiページをUI、Git、またはREST APIを通じて作成、更新、削除できましたが、GraphQLには対応していませんでした。今回のリリースで、GraphQL APIを通じてこれら3つの操作がすべて行えるようになりました。これらのミューテーションは実験的機能です。プロジェクトWikiはすべてのティアで利用可能で、グループWikiにはGitLab PremiumまたはUltimateが必要です。

このコントリビューションを提供してくださった[Ashish Savaliya](https://gitlab.com/Ash3941)さんに感謝します（[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259259)）。
