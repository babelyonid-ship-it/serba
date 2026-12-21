---
title: チャット通知をより細かく制御
stage: plan
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/project/integrations/gitlab_slack_application/#trigger-notifications-for-reviewer-changes"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/5238"
categories: [ Team Planning ]
weight: 50
---

Slack、Mattermost、その他のチャットインテグレーションに届く通知をより細かく制御できます。

- 誰かがレビューをリクエストしたとき、再度レビューをリクエストしたとき、またはレビュアーを削除したときに通知を受け取れます。
  マージリクエスト通知イベントを有効にして、[レビュアー変更通知を受け取る](../../../user/project/integrations/gitlab_slack_application.md#trigger-notifications-for-reviewer-changes)ことができます。
- イベントをトリガーしたユーザー、アクション、ターゲットブランチなど、条件に一致するマージリクエストとイシューのイベントのみを送信できます。
  これらのルールは、[インテグレーションAPIのイベントフィルター](../../../api/project_integrations.md#event-filters)で設定します。
