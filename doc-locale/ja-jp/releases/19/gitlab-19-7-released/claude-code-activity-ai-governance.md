---
title: Claude CodeのアクティビティをAIガバナンスにインポート
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/ai-governance/anthropic-compliance-api"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/647298
categories: [ AI Governance ]
level: primary
---

以前は、各デベロッパーがGitLab CLIをセットアップしない限り、AIガバナンスでClaude Codeのアクティビティを確認することができませんでした。
今回のリリースで、Anthropic Compliance APIを通じてClaude EnterpriseからClaude Codeのアクティビティを直接インポートできるようになりました。

トップレベルグループのOwnerロールを持つユーザーは、Anthropic Compliance Access Keyを追加できます。
GitLabはClaude Codeのセッションとトランスクリプトをインポートし、GitLabユーザーと照合します。
インポートされたセッションは、AIガバナンスダッシュボードおよび**監査ログ**タブに、GitLab Duo Agent Platformのアクティビティと並んで表示されます。

この機能はベータ版です。[イシュー647298](https://gitlab.com/gitlab-org/gitlab/-/work_items/647298)でフィードバックをお寄せください。
