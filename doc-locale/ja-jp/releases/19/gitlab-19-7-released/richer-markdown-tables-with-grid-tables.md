---
title: グリッドテーブルを使用してリッチなMarkdownテーブルを作成する
stage: plan
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/markdown/#grid-tables"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/460864
categories: [ Markdown ]
weight: 50
---

以前のバージョンのGitLabでは、Markdownテーブルの各セルを1行で記述する必要がありました。
複雑なテーブルを作成するには、HTMLを使用する必要がありました。

GitLab Flavored Markdownで[グリッドテーブル](../../../user/markdown.md#grid-tables)が使用できるようになりました。グリッドテーブルでは、以下のことが可能です。

- 行または列にまたがるセルを作成する。
- リスト、タスクリスト、複数の段落をセルに追加する。
- ヘッダー行とフッター行を追加する。
- 各列の幅を制御する。

リッチテキストエディターはグリッドテーブルを保持しません。
リッチテキストエディターから保存すると、変更を加えていない場合でも、グリッドテーブルはMarkdownまたはHTMLテーブルとして書き直されます。
