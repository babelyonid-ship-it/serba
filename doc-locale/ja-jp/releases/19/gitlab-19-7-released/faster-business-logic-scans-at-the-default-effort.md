---
title: デフォルトのエフォートでのビジネスロジックスキャンの高速化（ベータ版）
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: application_security_testing
documentation_link: "../../../user/application_security/business_logic_scanning/#configure-a-scan"
work_item: https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/work_items/4308
categories: [ SAST ]
level: secondary
---

ビジネスロジックスキャンはAIエージェントを使用して、パターンベースのSASTでは検出できない認可の欠陥を発見します。
デフォルトのエフォートでのリポジトリ全体のスキャンは、以前は約10分かかっていました。

デフォルトのエフォートティアである`low`は、レビューするファイルグループ数が少なくなりました。
12アプリケーションのベンチマークでは、新しいデフォルトの中央値は約4分で、使用するクレジットは約5分の1でした。
検出されたシードされた脆弱性の数は約半分でしたが、精度は同等でした。
以前の`low`および`standard`のファイルグループ制限は、それぞれ`standard`および`high`に適用されるようになり、400ファイルグループをレビューするティアはなくなりました。
より深くスキャンするには、`BL_SCAN_EFFORT` CI/CD変数を`standard`または`high`に設定してください。

新しいデフォルトは2026年12月8日に適用され、設定変更は不要です。
この機能は[ベータ版](../../../policy/development_stages_support.md#beta)です。
