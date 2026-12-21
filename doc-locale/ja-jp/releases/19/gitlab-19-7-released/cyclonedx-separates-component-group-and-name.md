---
title: CycloneDXコンポーネントのグループと名前を分離
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../api/dependency_list_export/#create-a-dependency-list-export"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273648
categories: [ Software Composition Analysis ]
co_create: true
weight: 140
---

以前のバージョンのGitLabでは、CycloneDX SBOMエクスポートでコンポーネントのグループが名前に組み込まれていたため、Mavenの依存関係はグループフィールドを持たない単一の文字列としてエクスポートされていました。これにより、グループと名前でコンポーネントを照合するダウンストリームのCycloneDXツールが正常に動作しない問題が発生していました。

APIで依存関係リストのエクスポートを作成する際に、コンポーネントのグループと名前を別々のフィールドとしてエクスポートするよう選択できるようになりました。このオプションは、プロジェクトおよびパイプラインのSBOMおよびCycloneDX 1.6 JSONエクスポートに適用されますが、グループには適用されません。既存のエクスポートはデフォルトでは変更されません。

このコントリビューションを提供してくださった[Harrison Peters](https://gitlab.com/hptrs)さんと[Bobby Nandigam](https://gitlab.com/bobby-nandigam)さんに感謝します（[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273648)）。
