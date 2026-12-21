---
title: GitLab Flexにおける予約トラッキングの明確化
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_flex_dashboard/#view-daily-usage-by-capability"
work_item: "https://gitlab.com/gitlab-org/customers-gitlab-com/-/work_items/20125"
categories: [ Consumables Cost Management ]
level: secondary
---

以前のバージョンのGitLabでは、GitLab Flexの月間概要ページの消費チャートで、予約分からの使用量が**Monthly reservation**というラベルで表示されていたため、
このラベルが予約そのものを指しているように読めていました。
また、月の途中の場合、**Total monthly reservation**の行には、日割り計算された金額ではなく、予約済みの全額が表示されていました。

チャートが次のように変更されました。

- クレジット機能タブでは系列名が**Credits used from reservation**、**GitLab Seats**タブでは**Seats used from reservation**と表示されるようになりました。
- クレジット機能の**Total monthly reservation**の行が、**Reservations**タブと一致する日割り計算された金額で表示されるようになりました。
  シートは日割り計算されないため、シートの行は変更されません。

詳細については、[機能別の日次使用量の表示](../../../subscriptions/gitlab_flex_dashboard.md#view-daily-usage-by-capability)を参照してください。
