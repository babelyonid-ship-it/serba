---
title: 使用データエクスポートにおける非課金対象の使用量
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_credits_dashboard/#export-usage-data"
work_item: "https://gitlab.com/gitlab-org/customers-gitlab-com/-/work_items/19770"
categories: [ Consumables Cost Management ]
level: secondary
---

以前のバージョンのGitLabでは、使用データエクスポートにプロモーションによってカバーされた使用量など、非課金対象の使用量が含まれていませんでした。
そのため、エクスポートに表示される使用量がGitLab内のGitLabクレジットダッシュボードより少なくなる場合がありました。

使用データエクスポートに非課金対象の使用量が含まれるようになりました。

- 日次サマリーファイルには、非課金対象の理由（プロモーション、ベータ、その他）ごとに列が追加されています。
- 使用イベントファイルには非課金対象のイベントが一覧表示され、各イベントが課金されたかどうか、課金されなかった場合はその理由が表示されます。

クレジット合計列には、引き続き課金対象の使用量のみが集計されます。
新しい列は既存の列の間に挿入されるため、列の位置で読み取るスクリプトがある場合は更新してください。

これは、カスタマーポータル内のGitLabクレジットダッシュボードおよびFlexダッシュボードからのエクスポートに適用されます。

詳細については、[使用データのエクスポート](../../../subscriptions/gitlab_credits_dashboard.md#export-usage-data)を参照してください。
