---
title: Wikiのナビゲーションと編集機能の改善
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../user/project/wiki/#sidebar"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/409915
categories: [ Wiki ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、Wikiのサイドバーはすべてのフォルダーを展開していました。
今回のリリースで、Wikiのナビゲーション、閲覧、編集が使いやすくなりました。

- [Wikiサイドバー](../../../user/project/wiki/_index.md#sidebar)にフォルダーツリー形式でページが表示されます。
  フォルダーはデフォルトで折りたたまれており、展開したフォルダーはブラウザーに保存されます。
- サイドバーのページの並び順を逆順にしたり、矢印キーで移動したりできます。
- 目次の表示・非表示をトグルで切り替えられます。
- Wikiのアクションメニューから[ページへのリンクをコピー](../../../user/project/wiki/_index.md#copy-a-link-to-a-wiki-page)できます。
- テキストは読みやすい幅で表示されます。テーブルや図など幅の広いコンテンツは、余分なスペースを活用できます。
- 未保存の変更がある状態でページを離れようとすると警告が表示され、編集の競合が発生した場合でも下書きが保持されます。
