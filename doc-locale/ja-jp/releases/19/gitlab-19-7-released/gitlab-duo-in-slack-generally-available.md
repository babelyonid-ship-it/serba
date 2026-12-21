---
title: GitLab Duo in Slackが一般提供開始
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: agent_foundations
documentation_link: "../../../user/project/integrations/gitlab_slack_application/#gitlab-duo"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/638482
categories: [ External Agents ]
level: secondary
weight: 50
---

GitLab Duo in Slackが、GitLab.com、GitLab Self-Managed、GitLab Dedicatedで一般提供を開始しました。
アプリが参加しているチャンネルまたはスレッドで`@GitLab`をメンションすると、GitLab Duoが会話のコンテキストに基づいて回答します。
会話をイシューに変換したり、ディスカッションを要約したり、イシューやマージリクエストを検索したり、プロジェクトに関する質問をしたりすることができます。

このリリースではウェブ検索機能も追加されました。
グループまたはインスタンスでウェブ検索が許可されている場合、GitLab DuoはSlackから直接、リリースノートやセキュリティアドバイザリなどの公開情報を[ウェブで検索](../../../user/project/integrations/gitlab_slack_application.md#search-the-web)できます。
