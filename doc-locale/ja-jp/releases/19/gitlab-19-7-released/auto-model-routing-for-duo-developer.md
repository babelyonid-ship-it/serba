---
title: GitLab Duo Developerの自動モデルルーティング
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed ]
stage: ai-powered
documentation_link: "../../../user/duo_agent_platform/model_selection#auto-model-routing-for-gitlab-duo-developer"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/24613
categories: [ Model Selection ]
level: secondary
---

自動モデルルーティングを使用すると、GitLabはタスクの複雑さに基づいて、各GitLab Duo Developerセッションに使用するモデルを選択します。
複雑さの低いタスクは小規模なモデルで実行でき、複雑さの高いタスクはより高性能なモデルで実行できます。

自動モデルルーティングが有効になっている場合、GitLab Duo DeveloperのGitLabデフォルトモデルが**自動**に置き換えられます。
特定のモデルを選択した場合、GitLabはそのモデルのみを使用し、ルーティングは行いません。

各リクエストは、処理するモデルに応じた係数に基づいてクレジットが課金されます。

この機能は[実験的機能](../../../policy/development_stages_support.md#experiment)です。
