---
title: Markdownへの動画とデザインの埋め込み
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../user/markdown/#embedded-content"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/282443
categories: [ Markdown ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、他のサイトでホストされている動画やデザインへのリンクのみ追加できました。

GitLab Flavored Markdownで[外部プロバイダーのコンテンツを埋め込む](../../../user/markdown.md#embedded-content)ことができるようになりました。

- YouTubeまたはFigmaのURLを使用した画像構文を使用するか、プロバイダーの埋め込みコードを貼り付けます。
- 埋め込みコンテンツの幅と高さを設定します。
- [リッチテキストエディター](../../../user/rich_text_editor.md#embed-external-content)から埋め込みコンテンツを挿入します。

埋め込みコンテンツはブラウザのSandbox内で読み込まれます。
一部のプロバイダーは、コンテンツを選択したときのみ読み込みます。

GitLab.comでは、YouTubeとFigmaが許可されています。
GitLab Self-ManagedおよびGitLab Dedicatedでは、埋め込みコンテンツはデフォルトで無効になっています。
管理者は[埋め込みコンテンツを有効にし、許可する埋め込みプロバイダーを選択](../../../administration/settings/embedded-content.md#choose-embed-providers)できます。
GitLab Self-Managedでは、管理者が内部ダッシュボードツールなど、独自のプロバイダーを追加することもできます。
