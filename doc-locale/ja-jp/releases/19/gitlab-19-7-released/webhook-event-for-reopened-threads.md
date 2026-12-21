---
title: スレッドが再開されたときに通知を受け取る
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/project/integrations/webhook_events/#merge-request-events"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261766
categories: [ Code Review Workflow ]
co_create: true
weight: 160
---

以前のバージョンのGitLabでは、マージリクエストのすべてのスレッドが解決されたときにWebhookがトリガーされていましたが、スレッドが再び未解決になった場合にはトリガーされていませんでした。

今回のリリースで、以前にすべてのスレッドが解決されていたマージリクエストでスレッドが未解決になった場合にも、GitLabがマージリクエストWebhookイベントをトリガーするようになりました。ペイロードにスレッドの状態が表示されるのは、**すべてのスレッドを解決する必要がある**設定が有効になっている場合のみです。それ以外の場合は、マージリクエストAPIを使用してスレッドの状態を確認してください。

このコントリビューションを提供してくださった[Oleksii Baranov](https://gitlab.com/olebaran)さんに感謝します（[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261766)）。
