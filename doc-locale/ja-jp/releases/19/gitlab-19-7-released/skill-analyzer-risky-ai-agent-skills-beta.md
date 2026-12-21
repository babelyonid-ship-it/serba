---
title: Skill AnalyzerでリスクのあるAIエージェントスキルを検出
tier: [ Ultimate ]
offering: [ gitlab_com ]
stage: software_supply_chain_security
documentation_link: "../../../user/ai-governance/governance-dashboard/#most-vulnerable-skills"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/646671
categories: [ AI Governance ]
level: primary
weight: 50
---

以前は、AIエージェントスキルが安全かどうかを確認する方法がありませんでした。
今回のリリースで、Skill Analyzerを使用して、グループおよびプロジェクト内の悪意のあるスキルやリスクのあるスキルを検出できるようになりました。

Skill Analyzerは、デフォルトブランチのパイプラインが正常に完了するたびにスキルファイルをスキャンします。
限定ベータ期間中、スキャンはGitLabクレジットを消費しません。
AIガバナンスダッシュボードの**最も脆弱なスキル**セクションでは、以下の情報を確認できます。

- 重大度別のオープンな検出結果の件数
- 判定結果付きの最も重大度の高いスキルの一覧
- 信頼スコアとリスクフラグを表示するサイドパネル
- **削除をリクエスト**を選択してスキルを削除するマージリクエストを作成するオプション

この機能は限定ベータ版です。
参加するには、[アクセスをリクエスト](https://about.gitlab.com/ja-jp/early-access-preview/#form)するか、GitLabアカウントチームにお問い合わせください。
フィードバックは[イシュー646671](https://gitlab.com/gitlab-org/gitlab/-/work_items/646671)にお寄せください。
