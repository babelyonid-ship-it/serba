---
title: グループ向けGitLab Duoセットアップガイド
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/turn_on_off"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23651
categories: [ DAP Adoption ]
level: secondary
weight: 50
---

以前のバージョンのGitLabでは、GitLab Duoエージェントとフローの設定が、グループ設定の複数のチェックボックスやセクションに分散していました。

今回のリリースで、グループ設定に4つのステップによるセットアップガイドが追加されました。ステップは「GitLab Duo」「Agent Platform」「エージェント」「フロー実行」の順に進みます。

新しいセットアップでは、以下の点が改善されています。

- 各ステップに現在のステータスが表示されます。
- グループRunnerの確認など、各種チェックが対応するステップ内に表示されます。
- すべての設定が一か所にまとめられ、重複がなくなりました。
- サブグループでは、トップレベルグループから継承している設定が明示され、トップレベルグループが管理する設定はロックされます。

GitLab.comでは、トップレベルグループのエージェントステップにも変更が加えられています。

- エージェントをオフにすると、個別にオンにしたエージェントを含む、すべての基盤エージェントがオフになります。
- 設定を保存した後にGitLabがリリースした基盤エージェントは、手動でオンにするまでオフのままになります。
