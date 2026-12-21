---
title: GitLab Duo CLIセッションのリンク済みアイテム
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/duo_agent_platform/sessions/#view-linked-items-for-a-session"
work_item: https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/work_items/3149
categories: [ Duo CLI ]
level: secondary
weight: 50
---

以前のバージョンのGitLab Duo CLIでは、GitLab Duoが作成したイシュー、マージリクエスト、コメントを確認するには、チャット履歴をスクロールして遡る必要がありました。
今回のリリースから、各セッションでそれらのアイテムがターミナルとGitLabの両方に一覧表示されるようになりました。
ターミナルで確認するには、`/linked-items`を実行し、アイテムを選択してブラウザで開きます。
アイテムはGitLabのセッション詳細の**リンク済みアイテム**セクションに表示されます。

セッションがアイテムをリンクするには、GitLab Duo CLI 10.5.0以降が必要です。
`/linked-items`コマンドにはGitLab Duo CLI 10.6.0以降およびGitLab 19.3以降が必要です。
**リンク済みアイテム**セクションにはGitLab 19.4以降が必要です。
`glab`でGitLab Duoが作成したアイテムがリンクされるのは、`glab` 1.102.0以降のみです。
