---
title: ページ崩れなしのゼロダウンタイムアップグレード
stage: gitlab_delivery
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "https://docs.gitlab.com/charts/installation/upgrade/#serve-assets-of-both-versions"
work_item: "https://gitlab.com/groups/gitlab-com/gl-infra/software-delivery/operate/-/work_items/24"
categories: [ Cloud Native Installation ]
weight: 50
---

ゼロダウンタイムアップグレード中は、両バージョンのGitLabのPodが同時に稼働します。
以前は、JavaScriptおよびCSSファイルのリクエストが、必ずしもそのリクエストを処理するPodから提供されるとは限らなかったため、ロールアウトが完了するまでの間、スタイルが適用されていないページや機能が壊れた状態でユーザーに表示されることがありました。

GitLab Helmチャート10.7.0では、Workhorseが両バージョンの静的アセットを配信するよう設定できるようになりました。これにより、アップグレード中もユーザーは中断なく作業を続けられます。
この機能はデフォルトで無効になっています。有効にするには、更新された[ゼロダウンタイムアップグレード手順](https://docs.gitlab.com/charts/installation/upgrade/#serve-assets-of-both-versions)に従って `gitlab.webservice.workhorse.altAssets` を設定してください。
この手順の最初のステップにはチャート10.7.0以降が必要なため、チャート10.7.0へのアップグレード自体は一部のみ対象となります。それ以降のアップグレードは完全に対象となります。
