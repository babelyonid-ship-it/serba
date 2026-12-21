---
title: 新しいMCPツールと信頼性の修正
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: agent_foundations
documentation_link: "../../../user/model_context_protocol/mcp_server_tools/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267734
categories: [ Agent Tools ]
co_create: true
weight: 100
---

いくつかのMCPサーバーツールの機能と信頼性が向上しました。

- [`validate_ci_file`](../../../user/model_context_protocol/mcp_server_tools_ci.md#validate_ci_file) は、コミット前に `.gitlab-ci.yml` ファイルをリントします。（[Parth Sharma](https://gitlab.com/dankparth)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267734)）
- [`delete_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#delete_pipeline) は、パイプラインを削除します。エージェントがツールリストでこのアクションを見つけられるようになりました。（[Priyanshu Jha](https://gitlab.com/CodewithJha)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274395)）
- [`get_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#get_pipeline) は、次回のポーリングまでの待機時間のヒントを返すようになりました。（[Pavan Kumar Sadashiv](https://gitlab.com/hrlpavan)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264863)）
- [`get_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#get_pipeline) は、GitLabが相対URLルート配下で動作している場合でも、パイプラインとジョブの正しいリンクを返すようになりました。（[Soham Sarode](https://gitlab.com/sohamsarode2312)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274887)）
- [`save_work_item`](../../../user/model_context_protocol/mcp_server_tools_work_items.md#save_work_item) は、マイルストーンをクリアできるようになりました。（[Arman Bishnoi](https://gitlab.com/armanbishnoi.official)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267013)）
- [`save_note`](../../../user/model_context_protocol/mcp_server_tools_core.md#save_note) と [`save_merge_request_review`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#save_merge_request_review) は、解決可能なマージリクエストスレッドを開始できるようになりました。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/278292)）
- [`save_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#save_merge_request) は、古いクライアントが以前の引数形式を使用してマージリクエストを作成しようとした場合でも、エラーが発生しなくなりました。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/277242)）
- [`get_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#get_merge_request) は、大きな差分によって変更ファイルが省略された場合にその旨を通知するようになりました。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273385)）
- [`get_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#get_merge_request) と [`get_work_item`](../../../user/model_context_protocol/mcp_server_tools_work_items.md#get_work_item) は、クライアントが競合するページサイズを送信した場合でも、ノートを正しくページングするようになりました。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/262007)）
- [`accept_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#accept_merge_request) は、マージトレーンを持つプロジェクトで自動マージ戦略が失敗した場合、即時マージではなくマージトレーンを提案するようになりました（GitLab PremiumおよびUltimate）。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/277562)）
- [`accept_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#accept_merge_request) と `save_merge_request_review` は、マージリクエストのhead SHAに対応する正しいフィールドをエージェントに案内するようになりました。（[Priyanshu Jha](https://gitlab.com/CodewithJha)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274392)）
- レート制限が適用された場合、ツールは汎用エラーではなく、明確なレート制限結果を返すようになりました。（[Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273332)）
- `get_file_contents` などのよくある誤ったツール名の呼び出しが、正しいツールに解決されるようになりました。（[Aryann Dwivedi](https://gitlab.com/aryanndwivedi2403)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268028)）
