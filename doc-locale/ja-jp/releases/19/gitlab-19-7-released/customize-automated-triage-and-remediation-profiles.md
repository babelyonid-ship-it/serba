---
title: 自動トリアージと修正プロファイルのカスタマイズ
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: security_risk_management
documentation_link: "../../../user/application_security/configuration/security_configuration_profiles/#automated-triage-and-remediation-profile"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/24451
categories: [ Security Testing Configuration ]
level: secondary
---

以前のバージョンのGitLabでは、3つのプリセットのいずれかを使用して、グループの自動トリアージと修正を有効にすることができました。
Standardが多数のマージリクエストを作成してしまう場合や、SASTの解決をオンデマンドのみに限定したい場合は、APIを使用して変更する必要がありました。

今回のリリースで、UIから[自動トリアージと修正プロファイル](../../../user/application_security/configuration/security_configuration_profiles.md#automated-triage-and-remediation-profile)を作成・編集できるようになりました。
任意のプロファイルを起点として、重大度、実行モード、CWEクラスなど、各フローの設定を変更できます。
依存関係スキャンの自動修正では、アップグレードポリシー、クールダウン、オープンマージリクエストの上限、および実行場所も設定できます。
変更内容は、そのプロファイルを使用するすべてのプロジェクトに適用されます。
