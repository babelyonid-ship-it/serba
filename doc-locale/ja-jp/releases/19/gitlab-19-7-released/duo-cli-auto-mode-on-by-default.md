---
title: GitLab DuoでAutoモードがデフォルトで利用可能に
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_clients
documentation_link: "../../../user/gitlab_duo_cli/use/#turn-auto-mode-on-or-off"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/639780
categories: [ Duo CLI, Duo Developer ]
level: secondary
weight: 50
---

GitLab Duo CLIでは、Autoモードがデフォルトで利用できるようになりました。
GitLab.comでは、VS CodeおよびJetBrains IDEのGitLab Duo Developerセッションでも利用可能です。
Autoモードでは、GitLab Duoがツールを事前確認なしに使用するため、タスクが中断されることはほとんどありません。
新しいセッションは引き続きビルドモードで開始されます。

このアップグレードにより、**デフォルトでオフ**に設定されているインスタンスが**デフォルトでオン**に変更されます。
その後、**デフォルトでオフ**に設定されているグループはその設定を継承しますが、上位のグループが**デフォルトでオン**または**常にオフ**に設定されている場合は除きます。
Autoモードがオフになっているプロジェクトも同様にオンに変更されますが、同じ例外が適用されます。
グループをオフのままにするには、GitLab Self-Managedをアップグレードする前に**常にオフ**に設定してください。
詳細は[アップグレードノート](../../../update/versions/gitlab_19_changes.md#gitlab-duo-cli-auto-mode-on-by-default)を参照してください。

GitLab Dedicatedでは、Autoモードは**デフォルトでオフ**のままです。
