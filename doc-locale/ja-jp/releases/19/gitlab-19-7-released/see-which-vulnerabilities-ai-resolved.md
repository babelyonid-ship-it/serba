---
title: AIが解決した脆弱性の数を確認する
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_dashboard/#resolution-breakdown"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/22408
categories: [ Vulnerability Management ]
level: secondary
---

以前のバージョンのGitLabでは、脆弱性修正のうちAIが対応した割合を確認することができませんでした。

[解決の内訳](../../../user/application_security/security_dashboard/_index.md#resolution-breakdown)チャートがプロジェクト、グループ、および組織のセキュリティダッシュボードで利用できるようになりました。
このチャートでは、過去30日、60日、または90日間に解決された脆弱性の数をソース別にグループ化して表示します。
マージされたGitLab Duo Agent Platformのマージリクエストが脆弱性にリンクされている場合、その脆弱性はAIによって解決されたとカウントされます。
手動による修正や依存関係の自動更新など、それ以外はすべてNon-AIとしてカウントされます。
チャートは「解決済み」に設定された脆弱性または検出されなくなった脆弱性をカウントし、却下された脆弱性は除外されます。

自動トリアージと修正を有効にすると、AIの割合がどのように変化するかを確認できます。

GitLab Self-Managedでは、高度な検索マイグレーションが完了した後にチャートデータが表示されます。
