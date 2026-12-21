---
title: GPGキーをその場で更新
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: create
documentation_link: "../../../user/project/repository/signed_commits/gpg/#update-a-gpg-key"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265240
categories: [ Repository Services ]
co_create: true
weight: 170
---

以前のバージョンのGitLabでは、GPGキーを追加した後に更新することができませんでした。有効期限を延長したり、サブキーを追加したりするには、キーを削除して再度追加する必要があり、その際にすべての署名済みコミットが再確認されていました。

今回のリリースで、同じキーの新しいバージョンを追加することで、その場で更新できるようになりました。既に検証済みのコミットは、署名に使用したサブキーが後から期限切れになった場合でも、検証済みのステータスを維持します。失効させたサブキーで署名されたコミットは、未検証としてマークされます。GitLab PremiumおよびUltimateでは、新しいバージョンがキーに何も追加しない場合を除き、更新内容が監査イベントとして記録されます。

このコントリビューションを提供してくださった[José M. Requena Plens](https://gitlab.com/jmrp)さんに感謝します（[MR 1](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265240)、[MR 2](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265298)、[MR 3](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265303)）。
