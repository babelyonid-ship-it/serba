---
title: GitLab Duo Agentic Chatで画像を添付する
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_chat/agentic_chat/#attach-images"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/20481
categories: [ Web Chat ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、GitLab Duo Agentic Chatに送信できるのはテキストのみでした。
このため、UIのバグやデザインを言葉で説明する必要がありました。

今回のリリースで、GitLab UIのChatメッセージに画像を添付できるようになりました。
スクリーンショットを貼り付けたり、GitLab Duoサイドバーに画像をドラッグしたり、コンピューターから選択したりできます。
ChatはエラーメッセージやUIデザインなど、画像に関する質問に回答できます。
各メッセージにPNG、JPEG、またはWebP形式の画像を最大5枚添付できます。

ファイルの添付はデフォルトで有効になっています。
GitLab.comでは、グループのオーナーがトップレベルグループに対して無効にできます。
GitLab Self-ManagedおよびGitLab Dedicatedでは、管理者がインスタンスに対して無効にできます。
