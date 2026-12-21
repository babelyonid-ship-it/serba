---
title: パイプラインジョブ全体でテスト結果を検索
stage: verify
level: secondary
co_create: true
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../ci/testing/unit_test_reports/#search-test-results-in-a-pipeline"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/issues/213691"
categories: [ Code Testing and Coverage ]
weight: 50
---

以前のバージョンのGitLabでは、パイプライン内のジョブ全体でテスト結果を検索することができませんでした。
特定のテストケースを見つけるには、各ジョブのテストスイートを開いてブラウザで検索する必要がありました。
並列テストジョブが多いパイプラインでは、どのジョブがそのテストを実行したかわからないことも多く、検索に時間がかかっていました。

パイプライン詳細の**テスト**タブから、テスト名またはクラスの一部でテスト結果を検索できるようになりました。
サマリービューから検索すると、すべてのジョブからの一致結果が、各一致のジョブ、ステータス、所要時間とともに1つのリストで表示されます。
特定のジョブのみを検索するには、検索前にそのテストスイートを選択してください。
すべてのジョブに検索範囲を広げるには、**すべてのジョブを検索**を選択してください。

このコミュニティコントリビューションを提供してくださった、[Saurav Kumar](https://gitlab.com/arcesium-kumsaura)さんに感謝します！
