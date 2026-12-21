---
title: GitLab Duo ウェブ検索からウェブサイトをブロック
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_chat/agentic_chat/#block-domains-for-web-search"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/604066
categories: [ Web Chat ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、GitLab Duo Agentic Chatのウェブ検索をオンまたはオフにすることはできましたが、信頼できないサイトや情報源として使用したくないサイトを除外することはできませんでした。

今回のリリースで、ウェブ検索がオンの場合にChatが検索・参照しないドメインを最大100件ブロックできるようになりました。
ドメインをブロックすると、そのサブドメインも同時にブロックされます。つまり、`example.com` をブロックすると `docs.example.com` もブロックされます。

GitLab.comでは、グループオーナーがトップレベルグループのリストを管理します。
GitLab Self-ManagedおよびGitLab Dedicatedでは、管理者がインスタンスのリストを管理します。
リストへの変更はそれぞれ監査イベントとして記録されます。
