---
title: 依存関係スキャンとシークレット検出のトリアージおよび修正ファネル
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated, gitlab_dedicated_for_government ]
stage: security_risk_management
documentation_link: "../../../user/application_security/security_dashboard/#triage-and-remediation-funnel"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23692
categories: [ Vulnerability Management ]
level: secondary
---

以前のバージョンのGitLabでは、セキュリティダッシュボードのトリアージおよび修正ファネルはSASTのみを対象としていました。
依存関係スキャンやシークレット検出の脆弱性が検出から修正までどのように移行するかを確認することはできませんでした。

今回のリリースで、プロジェクトおよびグループのセキュリティダッシュボードのファネルが3つのレポートタイプに対応しました。
**SAST**、**Dependency Scanning**、または**Secret Detection**を選択して切り替えることができます。

- Dependency Scanningでは、検出された脆弱性、自動修正マージリクエストが作成された脆弱性、およびマージ済みの自動修正マージリクエストによって修正された脆弱性が表示されます。
- Secret Detectionでは、検出されたシークレット、シークレット誤検出検知による真陽性、および解決済みの真陽性が表示されます。

ファネルを使用して、各スキャナーでトリアージと修正が滞っている箇所や、次に有効にすべき機能を確認してください。
