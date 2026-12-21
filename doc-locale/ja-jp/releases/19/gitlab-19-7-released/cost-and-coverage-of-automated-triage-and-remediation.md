---
title: トリアージと修正のコストとカバレッジを追跡する
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_inventory/#capabilities-enabled"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/640166
categories: [ Security Testing Configuration ]
level: secondary
---

自動トリアージと修正のフローのほとんどはGitLabクレジットを消費し、消費量は検出結果の数に応じてスケールします。
以前のバージョンのGitLabでは、プリセットを適用しなければそのコストを確認することができませんでした。
セキュリティインベントリはプロジェクトごとにフローのステータスを表示するのみで、グループ全体のカバレッジの概要は表示されませんでした。

今回のリリースで、[トリアージと修正ウィザード](../../../user/application_security/configuration/security_configuration_profiles.md#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard)が、適用前に最近の検出結果に基づいた月間クレジットの推定値を表示するようになりました。
適用後は、セキュリティインベントリの[**有効な機能**](../../../user/application_security/security_inventory/_index.md#capabilities-enabled)で、自動トリアージと修正が有効なプロジェクトと無効なプロジェクトの数を確認できます。
行を選択してインベントリをフィルタリングするか、**設定を表示**を選択して「自動トリアージと修正」タブを開きます。
