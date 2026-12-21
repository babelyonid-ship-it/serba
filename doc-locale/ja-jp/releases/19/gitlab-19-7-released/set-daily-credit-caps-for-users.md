---
title: ユーザーの1日あたりのクレジット上限を設定
tier: [ Premium, Ultimate ]
offering: [ gitlab_com ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_credits_dashboard/#set-daily-user-caps"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272630"
categories: [ Consumables Cost Management ]
level: secondary
---

以前のバージョンのGitLabでは、ユーザーが消費するGitLabクレジットに対して月次上限のみを設定できました。

**クレジット上限**ページで、1日あたりの上限を設定できるようになりました。

- デフォルトの1日あたりの上限はすべてのユーザーに適用され、特定のユーザーには個別の上限を設定できます。
- 1日あたりの上限は、含まれているクレジットを含め、ユーザーがその日に消費したすべてのクレジットを集計します。
- 1日あたりの上限に達したユーザーは、00:00 UTC に使用量がリセットされるまで、クレジットベースの機能を使用できません。

月次上限は引き続き適用されます。
いずれかの上限に先に達した時点で、そのユーザーはブロックされます。
