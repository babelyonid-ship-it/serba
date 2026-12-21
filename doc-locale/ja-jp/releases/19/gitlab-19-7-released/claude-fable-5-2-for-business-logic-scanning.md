---
title: ビジネスロジックスキャンにClaude Fable 5.2を使用可能（ベータ版）
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed ]
stage: application_security_testing
documentation_link: "../../../user/application_security/business_logic_scanning/#configure-a-scan"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/641296
categories: [ SAST ]
level: secondary
---

ビジネスロジックスキャンのモデルとして、Claude Fable 5.2を選択できるようになりました。
GitLab.comでは、Ultimateの最上位グループであれば、**ビジネスロジックセキュリティスキャン**のモデル設定でClaude Fable 5.2を選択できます。
GitLab Self-Managedインスタンスでは、GitLabがビジネスロジックスキャンを有効にしている場合、管理者がモデルを選択します。

`standard`のエフォートティアで11のベンチマークアプリケーションを対象にテストしたところ、Claude Fable 5.2はシードされた脆弱性の63%を検出しました。これはClaude Sonnet 5.5の35%を大きく上回る結果です。
精度はほぼ同等でした。
Claude Fable 5.2によるリポジトリ全体のスキャンは、Claude Sonnet 5.5と比較して数倍のクレジットを消費し、処理時間も長くなります。
デフォルトモデルはClaude Sonnet 5.5のままです。

Claude Fable 5.2は、ベンダー側でのデータ保持期間に制限があります。
データの完全な非保持が必要な場合は、Claude Sonnet 5.5をご使用ください。
この機能は[ベータ版](../../../policy/development_stages_support.md#beta)です。
