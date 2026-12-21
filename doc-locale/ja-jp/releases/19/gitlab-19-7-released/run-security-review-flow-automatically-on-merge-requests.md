---
title: マージリクエストでセキュリティレビューフローを自動実行（ベータ版）
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: application_security_testing
documentation_link: "../../../user/application_security/security_review/#review-merge-requests-automatically"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/602320
categories: [ SAST ]
level: secondary
---

セキュリティレビューフローは、認可チェックの欠落などのビジネスロジックの脆弱性をマージリクエストのレビュースレッドに投稿します。
GitLab 19.6以前は、すべてのマージリクエストに対してフローをレビュアーとして手動で割り当てる必要がありました。

GitLabが提供する**セキュリティレビュー**プロファイルをプロジェクトまたはグループに適用できるようになりました。
プロファイルを適用すると、マージリクエストの作成時またはレビュー準備完了のマーク時に、レビュアーの割り当てなしでフローが自動的にレビューを実行します。
プロファイルはビジネスロジックスキャンの代わりにセキュリティレビューフローを実行します。
検出結果はレビュースレッドにのみ表示され、マージリクエストのセキュリティウィジェットには表示されません。

自動レビューは、ネームスペースのGitLabクレジットから課金されます。
この機能は[ベータ版](../../../policy/development_stages_support.md#beta)です。
