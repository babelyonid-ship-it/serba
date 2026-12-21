---
title: 特定のコメントに対してTodoアイテムを追加する
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../user/todos/#create-a-to-do-item-for-a-comment"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/628762
categories: [ Notifications ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、Todoリストでイシューやマージリクエストに注意が必要であることは確認できましたが、どのコメントに対してかまでは分かりませんでした。
長いスレッドでは、自分宛てのリクエストを見つけるためにディスカッション全体を読み直す必要がありました。

今回のリリースで、イシュー、マージリクエスト、エピック、またはタスクの[特定のコメントに対してTodoアイテムを追加](../../../user/todos.md#create-a-to-do-item-for-a-comment)できるようになりました。
Todoアイテムはそのコメントにダイレクトリンクされるため、すぐに該当箇所に戻ることができます。
完了したら、コメントの**その他のアクション**メニューからTodoアイテムを完了としてマークしてください。
コミット固有のページ上のコメントは、マージリクエスト内に表示される場合でもサポートされません。

この機能は[ベータ版](../../../policy/development_stages_support.md#beta)です。
