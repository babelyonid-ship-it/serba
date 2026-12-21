---
title: GitLab Secret Scanningが一般提供開始
stage: application_security_testing
level: primary
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/application_security/secret_detection/gitlab_secret_scanner/"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/22416"
categories: [ Secret Detection ]
weight: 20
---

パイプラインのシークレット検出に使用する代替アナライザーであるGitLab Secret Scanningが、一般提供（GA）を開始しました。
デフォルトのアナライザーに置き換わるものであり、以下の機能が追加されています。

- 既知のフォーマットを持たないパスワードやその他の認証情報に対する汎用シークレット検出。
- Base64値に隠されたシークレットの検出。
- プレースホルダー、テストデータ、サンプル値を除外する誤検出低減機能。
- 信頼度レベル: 誤検出を最小限に抑えるデフォルトの`high`、最も広いカバレッジを提供する`low`、またはバランスを取る`medium`。
- 4ベンダーの21種類から、49ベンダーの87種類のトークンタイプへと拡張された有効性チェック。

GitLab Secret Scanningはオプトイン方式です。
使用を開始するには、[アナライザーを有効にする](../../../user/application_security/secret_detection/gitlab_secret_scanner/_index.md#turn-on-the-analyzer)を参照してください。
両方のアナライザーで検出された検出結果は引き継がれます。

切り替える前に、新しい汎用検出結果がマージリクエストをブロックする可能性があるため、ルールセットのカスタマイズとマージリクエスト承認ポリシーを確認してください。

フィードバックは[イシュー647128](https://gitlab.com/gitlab-org/gitlab/-/work_items/647128)でお寄せください。
