---
title: ACPクライアントでGitLab Duo CLIを使用する（実験的機能）
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_cli/use/#use-the-gitlab-duo-cli-in-an-acp-client"
work_item: https://gitlab.com/groups/gitlab-org/editor-extensions/-/work_items/240
categories: [ Duo CLI ]
level: secondary
weight: 50
---

以前は、ZedなどGitLab拡張機能のないエディターでGitLab Duoとチャットすることができませんでした。
JetBrains IDEでは、JetBrains AI AssistantインターフェースでGitLab Duoをエージェントとして利用できませんでした。
今回のリリースで、Zed、JetBrains IDEなど、Agent Client Protocol（ACP）をサポートするエディターでGitLab Duoとチャットできるようになりました。
GitLab Duo CLIは、ビルドモードとプランモードを備えた実験的エージェントとして、エディター独自のインターフェース内で動作します。

ACPクライアントでGitLab Duoを使用するには、GitLab Duo CLI 10.5.0以降をスタンドアロンツールとしてインストールしてください。
