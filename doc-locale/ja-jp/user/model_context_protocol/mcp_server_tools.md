---
stage: Agent Foundations
group: Agent Execution
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: これらのツールを使用して、GitLab MCPサーバーを介してGitLabとやり取りします。
title: GitLab MCPサーバーツール
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: 一般提供

{{< /details >}}

> [!warning]
> この機能に関するフィードバックを提供するには、[イシュー630189](https://gitlab.com/gitlab-org/gitlab/-/issues/630189)にコメントしてください。

GitLab MCPサーバーは、既存のGitLabワークフローと連携して動作する一連のツールを提供します。これらのツールを使用して、GitLabと直接やり取りし、一般的なGitLabの操作を実行できます。

各ツールは[ツールセット](mcp_server.md#select-tool-groups-toolsets)に属しており、これによってGitLab MCPサーバーが特定の接続に対してそのツールを返すかどうかが制御されます。エージェントが想定しているツールを見つけられない場合は、そのツールセットが有効になっているかどうかを確認してください。

## ツールセット別のツール {#tools-by-toolset}

| ツールセット | 説明 | ツール |
|---------|-------------|-------|
| [`meta`](mcp_server_tools_meta.md) | バージョンなど、GitLab MCPサーバーに関する情報を取得します。 | [`get_mcp_server_version`](mcp_server_tools_meta.md#get_mcp_server_version) |
| [`core`](mcp_server_tools_core.md) | プロジェクトの取得と作成、ユーザーとグループの取得、プロジェクト、グループ、プロジェクトメンバー、To-Doアイテム、コントリビューションイベント、マイルストーンの一覧表示を行います。To-Doアイテムを完了にし、コメントを追加し、GitLabを検索し、ラベルを検索し、コードをセマンティックに検索し、GitLab Pagesのコンテンツを読み取ります。 | [`get_project`](mcp_server_tools_core.md#get_project)、[`save_project`](mcp_server_tools_core.md#save_project)、[`get_user`](mcp_server_tools_core.md#get_user)、[`get_group`](mcp_server_tools_core.md#get_group)、[`list_groups`](mcp_server_tools_core.md#list_groups)、[`list_projects`](mcp_server_tools_core.md#list_projects)、[`list_project_members`](mcp_server_tools_core.md#list_project_members)、[`list_todos`](mcp_server_tools_core.md#list_todos)、[`list_user_events`](mcp_server_tools_core.md#list_user_events)、[`list_milestones`](mcp_server_tools_core.md#list_milestones)、[`save_note`](mcp_server_tools_core.md#save_note)、[`save_todo`](mcp_server_tools_core.md#save_todo)、[`search`](mcp_server_tools_core.md#search)、[`search_labels`](mcp_server_tools_core.md#search_labels)、[`semantic_search`](mcp_server_tools_core.md#semantic_search)、[`get_pages_content`](mcp_server_tools_core.md#get_pages_content) |
| [`merge_requests`](mcp_server_tools_merge_requests.md) | マージリクエストの作成、更新、読み取り、一覧表示、レビュー、承認、および提案の適用を行います。 | [`save_merge_request`](mcp_server_tools_merge_requests.md#save_merge_request)、[`get_merge_request`](mcp_server_tools_merge_requests.md#get_merge_request)、[`list_merge_requests`](mcp_server_tools_merge_requests.md#list_merge_requests)、[`get_merge_request_commits`](mcp_server_tools_merge_requests.md#get_merge_request_commits)（非掲載、廃止）、[`get_merge_request_diffs`](mcp_server_tools_merge_requests.md#get_merge_request_diffs)（非掲載、廃止）、[`get_merge_request_pipelines`](mcp_server_tools_merge_requests.md#get_merge_request_pipelines)（非掲載、廃止）、[`get_merge_request_conflicts`](mcp_server_tools_merge_requests.md#get_merge_request_conflicts)（非掲載、廃止）、[`get_merge_request_notes`](mcp_server_tools_merge_requests.md#get_merge_request_notes)（非掲載、廃止）、[`save_merge_request_review`](mcp_server_tools_merge_requests.md#save_merge_request_review)、[`accept_merge_request`](mcp_server_tools_merge_requests.md#accept_merge_request)、[`apply_suggestion`](mcp_server_tools_merge_requests.md#apply_suggestion) |
| [`work_items`](mcp_server_tools_work_items.md) | 作業アイテムの作成、更新、読み取り、一覧表示、リンクを行い、作業アイテムのタイプと保存済みビューを一覧表示します。 | [`get_work_item`](mcp_server_tools_work_items.md#get_work_item)、[`get_workitem_notes`](mcp_server_tools_work_items.md#get_workitem_notes)（非掲載、廃止）、[`get_work_item_types`](mcp_server_tools_work_items.md#get_work_item_types)、[`link_work_items`](mcp_server_tools_work_items.md#link_work_items)、[`get_saved_view_work_items`](mcp_server_tools_work_items.md#get_saved_view_work_items)、[`list_work_item_saved_views`](mcp_server_tools_work_items.md#list_work_item_saved_views)、[`save_work_item`](mcp_server_tools_work_items.md#save_work_item)、[`list_work_items`](mcp_server_tools_work_items.md#list_work_items)、[`create_issue`](mcp_server_tools_work_items.md#create_issue)（非掲載、廃止）、[`get_issue`](mcp_server_tools_work_items.md#get_issue)（非掲載、廃止） |
| [`repository`](mcp_server_tools_repository.md) | ブランチとコミットの作成、プロジェクトのフォーク、ブランチ、ファイル、リポジトリツリー、コミット、リリース、タグの読み取りを行います。 | [`add_branch`](mcp_server_tools_repository.md#add_branch)、[`fork_repository`](mcp_server_tools_repository.md#fork_repository)、[`list_branches`](mcp_server_tools_repository.md#list_branches)、[`get_repository_file`](mcp_server_tools_repository.md#get_repository_file)、[`list_repository_tree`](mcp_server_tools_repository.md#list_repository_tree)、[`get_commit`](mcp_server_tools_repository.md#get_commit)、[`list_commits`](mcp_server_tools_repository.md#list_commits)、[`list_releases`](mcp_server_tools_repository.md#list_releases)、[`list_tags`](mcp_server_tools_repository.md#list_tags)、[`add_commit`](mcp_server_tools_repository.md#add_commit) |
| [`ci`](mcp_server_tools_ci.md) | パイプライン、ジョブ、ジョブアーティファクト、パイプラインスケジュールを読み取ります。パイプラインの実行、再試行、キャンセル、名前変更、削除を行い、手動ジョブを実行します。 | [`get_pipeline`](mcp_server_tools_ci.md#get_pipeline)、[`get_pipeline_jobs`](mcp_server_tools_ci.md#get_pipeline_jobs)（非掲載、廃止）、[`get_job`](mcp_server_tools_ci.md#get_job)、[`get_artifact_file`](mcp_server_tools_ci.md#get_artifact_file)、[`list_pipelines`](mcp_server_tools_ci.md#list_pipelines)、[`list_pipeline_schedules`](mcp_server_tools_ci.md#list_pipeline_schedules)、[`save_pipeline`](mcp_server_tools_ci.md#save_pipeline)、[`save_pipeline_job`](mcp_server_tools_ci.md#save_pipeline_job)、[`delete_pipeline`](mcp_server_tools_ci.md#delete_pipeline)、[`validate_ci_file`](mcp_server_tools_ci.md#validate_ci_file)、[`manage_pipeline`](mcp_server_tools_ci.md#manage_pipeline)（非掲載、廃止） |
| [`duo_agent_platform`](mcp_server_tools_duo_agent_platform.md) | GitLab Duoエージェントとフローの一覧表示、セッションの開始、セッションステータスの確認、セッションへの入力送信を行います。 | [`list_duo_agents_and_flows`](mcp_server_tools_duo_agent_platform.md#list_duo_agents_and_flows)、[`start_duo_session`](mcp_server_tools_duo_agent_platform.md#start_duo_session)、[`list_duo_sessions`](mcp_server_tools_duo_agent_platform.md#list_duo_sessions)、[`get_duo_session`](mcp_server_tools_duo_agent_platform.md#get_duo_session)、[`send_duo_session_input`](mcp_server_tools_duo_agent_platform.md#send_duo_session_input) |
| [`wikis`](mcp_server_tools_wikis.md) | Wikiページの一覧表示と読み取りを行います。 | [`list_wiki_pages`](mcp_server_tools_wikis.md#list_wiki_pages)、[`get_wiki_page`](mcp_server_tools_wikis.md#get_wiki_page) |
| [`code_security`](mcp_server_tools_code_security.md) | 脆弱性の一覧表示、読み取り、更新を行い、プロジェクトおよびグループにセキュリティスキャンプロファイルをアタッチします。 | [`list_vulnerabilities`](mcp_server_tools_code_security.md#list_vulnerabilities)、[`get_vulnerability`](mcp_server_tools_code_security.md#get_vulnerability)、[`save_vulnerability`](mcp_server_tools_code_security.md#save_vulnerability)、[`attach_scan_profile`](mcp_server_tools_code_security.md#attach_scan_profile) |
| [`orbit`](mcp_server_tools_orbit.md) | GitLab Orbitにクエリを実行し、エンティティとそのグラフの近傍を読み取ります。 | `query_graph`などのOrbitコマンドごとに1つのツール、および`get_orbit_context`ツール |
