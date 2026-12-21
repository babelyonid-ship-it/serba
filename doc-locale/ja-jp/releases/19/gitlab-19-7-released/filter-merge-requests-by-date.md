---
title: 日付によるマージリクエストのフィルタリング
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/project/merge_requests/#filter-the-list-of-merge-requests"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273921
categories: [ Code Review Workflow ]
co_create: true
weight: 130
---

以前のバージョンのGitLabでは、イシューやワークアイテムのリストにはすでに日付フィルターが存在していたにもかかわらず、マージリクエストリストを作成日や更新日でフィルタリングすることができませんでした。

今回のリリースで、**作成日**または**更新日**によるマージリクエストリストのフィルタリングが可能になりました。「以降」および「以前」の演算子を使用できます。フィルタリングされたリストをCSVとしてエクスポートする際も、同じフィルターが適用されます。

このコントリビューションを提供してくださった[Radek Antoniuk](https://gitlab.com/rantoniuk)さんに感謝します（[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273921)）。
