---
title: PCI DSSコンプライアンスフレームワークテンプレート
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/compliance/compliance_frameworks/#create-a-compliance-framework-from-a-template"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/275262
categories: [ Compliance Management ]
co_create: true
weight: 120
---

以前のバージョンのGitLabでは、**テンプレートから作成**にPCI DSSが含まれていませんでした。今回のリリースで、PCI DSS v4.0.1テンプレートから直接コンプライアンスフレームワークを作成できるようになりました。13の要件と22のコントロールがあらかじめ設定されており、必要に応じてフレームワークを編集して要件の追加、削除、変更が可能です。

このコントリビューションを提供してくださった[Vanshaj Poonia](https://gitlab.com/VanshajPoonia)さんに感謝します（[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/275262)）。
