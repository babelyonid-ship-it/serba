---
stage: Orbit
group: Context Systems
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: クエリの実行、エンティティの検索、Orbitのコンテキストとスキルの取得を行うREST APIです。
title: Orbit API
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.10で[機能フラグ](../administration/feature_flags/_index.md)（`knowledge_graph`という名前）を使用した[実験](../policy/development_stages_support.md)として[導入](https://gitlab.com/groups/gitlab-org/-/epics/19744)されました。デフォルトでは無効になっています。
- GitLab 19.1で実験からベータに[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/237959)されました。
- GitLab 19.3で[GitLab.comで有効化](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/245620)されました。
- GQLモードは、`orbit_gql_queries`という名前の[機能フラグ](../administration/feature_flags/_index.md)を使用して、GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256465)されました。デフォルトでは無効になっています。
- 機能フラグ`knowledge_graph`は、GitLab 19.5で[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259054)されました。
- GitLab 19.5で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259054)になりました。
- GitLab 19.6でGQLモードが[GitLab.comで有効化](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265010)されました。
- 機能フラグ`orbit_gql_queries`は、GitLab 19.6で[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261947)されました。GQLが唯一のクエリ言語です。

{{< /history >}}

このAPIを使用して、[Orbit](https://docs.gitlab.com/orbit/)のクエリや名前付きクエリの実行、エンティティの検索、エンティティのコンテキストとスキルの取得を行います。

## エンドポイントリファレンス {#endpoint-reference}

Orbitエンドポイントのパス、パラメータ、レスポンスについては、[インタラクティブAPIリファレンス](https://api.gitlab.com/rest/#tag/orbit)を参照してください。インタラクティブリファレンスには`GET /orbit/grep`は含まれません。

## レート制限 {#rate-limits}

Orbitクエリのレート制限では、デフォルトでユーザーごとに1分あたり60リクエストが許可されます。管理者は、[制限の変更とユーザーの除外](../integration/orbit.md#configure-orbit-rate-limits)を行うことができます。

これらのリクエストは制限にカウントされます:

- `GET /orbit/grep`
- `POST /orbit/context`
- `POST /orbit/query`
- `POST /orbit/query/:name`
- `GET /orbit/skills`、`GET /orbit/skills/:name`、`GET /orbit/skills/:name/*path`（`HEAD`リクエストを含む）
- MCPエンドポイント`POST /orbit/mcp`の`query_graph`コマンド

制限を超えると、エンドポイントは`Retry-After`ヘッダー付きで`429 Too Many Requests`を返します。

## エンドポイントのステータス {#endpoint-status}

各エンドポイントには独自のステータスがあります。[実験的](../policy/development_stages_support.md#experiment)エンドポイントは、予告なく変更または削除される場合があります。

| エンドポイント | ステータス |
|----------|--------|
| `POST /orbit/query` | 一般提供 |
| `POST /orbit/query/:name` | 一般提供 |
| `GET /orbit/skills` | 一般提供 |
| `GET /orbit/skills/:name` | 一般提供 |
| `GET /orbit/skills/:name/*path` | 一般提供 |
| `GET /orbit/grep` | 実験的機能 |
| `POST /orbit/context` | 実験的機能 |

## 検索に一致するすべてのグラフエンティティを一覧表示する {#list-all-graph-entities-that-match-a-search}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.6で[実験](../policy/development_stages_support.md)として[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256404)されました。

{{< /history >}}

検索に一致するすべてのグラフエンティティを一覧表示します。このエンドポイントは、プロジェクトまたはグループ内の読み取り可能なエンティティを検索し、Orbitエンティティトークンを返します。結果はGitLab検索を使用しており、グラフがエンティティをインデックス化する前に利用可能になる場合があります。このエンドポイントは、スコープごとに個別にZoekt、高度な検索、または基本検索を選択します。選択されたすべてのスコープは`status`を伴って`scopes`に表示されるため、空のスコープが、スキップされたもの、利用不可のもの、失敗したものと区別できます。

ターゲットのトップレベルグループ内のグループでレポーターロール以上が必要であり、そのトップレベルグループでOrbitがオンになっている必要があります。プロジェクトのみのメンバーなど、Orbitが有効なトップレベルグループのいずれにもレポーターメンバーシップがない場合、エンドポイントは`403 Forbidden`を返します。それ以外の場合、Orbitが有効なトップレベルグループの外部にあるターゲットは`404 Not Found`を返します。インスタンスライセンスがOrbitを対象としている場合、管理者モードの管理者と監査担当者は、ターゲットのトップレベルグループでOrbitがオンになっている必要があるだけです。GitLab.comでは、他のOrbitエンドポイントと同様に、通常のOrbitの権利（対象となるトップレベルグループでのレポーターメンバーシップ）が引き続き必要です。[きめ細かい個人アクセストークン](../auth/tokens/fine_grained_access_tokens_rest.md)を使用する場合、トークンには`read_orbit`と`use_global_search`の権限が必要です。次の場合、エンドポイントは`400 Bad Request`を返します:

- GitLab検索が、ストップワードや短すぎる、または長すぎる用語など、検索を不正なものとして扱う場合。
- `per_scope`が`limit`より大きい場合。
- `scopes`が空であるか、不明なスコープが含まれている場合。

このエンドポイントは[Orbitクエリのレート制限](#rate-limits)にカウントされます。また、[検索レート制限](../administration/instance_limits.md#search-rate-limit)に1回カウントされ、さらに検索するスコープごとに1回ずつカウントされます。検索が開始する前に検索レート制限を超えた場合、エンドポイントは`429 Too Many Requests`を返します。検索中にその制限に達すると、残りのスコープは検索を行わずに`rate_limited`を返します。

```plaintext
GET /orbit/grep
```

サポートされている属性は以下のとおりです: 

| 属性 | タイプ | 必須 | 説明 |
|-----------|------|----------|-------------|
| `search` | 文字列 | はい | 検索語句。先頭と末尾の空白を削除した後、2〜256バイトである必要があります。 |
| `full_path` | 文字列 | 条件付き | プロジェクトまたはグループのフルパス。最大255文字。`namespace_id`と`project_id`が省略されている場合は必須です。 |
| `limit` | 整数 | いいえ | 最大の合計結果数。1〜50。デフォルトは20です。 |
| `namespace_id` | 整数 | 条件付き | グループのID。`full_path`と`project_id`が省略されている場合は必須です。 |
| `per_scope` | 整数 | いいえ | スコープごとの最大結果数。1〜10、かつ`limit`以下。デフォルトは5です。 |
| `project_id` | 整数 | 条件付き | プロジェクトのID。`full_path`と`namespace_id`が省略されている場合は必須です。 |
| `response_format` | 文字列 | いいえ | レスポンス形式。`raw`または`llm`のいずれか。デフォルトは`raw`です。 |
| `scopes` | 文字列配列 | いいえ | カンマ区切りのリスト、または繰り返しの`scopes[]`パラメータとして指定する検索対象のスコープ。有効な値: `work_items`、`merge_requests`、`blobs`、`commits`、`notes`、`milestones`、`users`、`projects`、`groups`、`branches`、または`MergeRequest`、`mr`、`issue`、`comment`などのノードタイプ、単数形、もしくはエイリアス。`branches`を除くすべてのスコープがデフォルトです。 |

`full_path`、`namespace_id`、`project_id`のいずれか1つのみを指定してください。スコープは、作業アイテム、マージリクエスト、blob、コミット、ノート、マイルストーン、ユーザー、プロジェクト、グループ、ブランチの固定順序で検索されます。合計の`limit`は選択されたスコープにのみ適用されます。`branches`は、プロジェクト内のブランチ名と一致します。コードを読み取る権限、およびきめ細かいトークンの場合は`read_branch`が必要です。それ以外の場合は、`not_available_for_target`を返します。

成功した場合は[`200 OK`](rest/troubleshooting.md#status-codes)を返し、`response_format=raw`の場合、次のレスポンス属性を返します:

| 属性 | タイプ | 説明 |
|-----------|------|-------------|
| `request` | オブジェクト | 有効なリクエスト値: `search`、`limit`、`per_scope`。 |
| `result_count` | 整数 | 返された結果の数。 |
| `results` | オブジェクト配列 | すべてのスコープの結果（スコープの順序どおり）。 |
| `results[].id` | 整数または文字列 | エンティティID。コミットの場合はコミットSHA、ファイルとブランチの場合は`null`です。 |
| `results[].matches` | オブジェクト配列 | 検索タイプがそれらを返す場合の、ファイルの一致した行。各エントリには`start_line`、`end_line`、`text`があります。基本検索では、各ファイルの最初の一致のみを保持します。 |
| `results[].reference` | オブジェクト | 構造化されたエンティティ参照。 |
| `results[].scope` | 文字列 | 結果を返したスコープ。 |
| `results[].state` | 文字列 | 作業アイテムの状態（`opened`または`closed`）、マージリクエストの状態（`opened`、`closed`、`locked`、または`merged`）、またはマイルストーンの状態（`active`または`closed`）。 |
| `results[].text` | 文字列 | 200文字に切り捨てられた1行の結果テキスト。 |
| `results[].token` | 文字列 | `Type[id]`形式のエンティティトークン、またはコミットとブランチの場合は`path@ref`。ファイルの場合は`null`。 |
| `results[].type` | 文字列 | Orbitエンティティタイプ。 |
| `scopes` | オブジェクト配列 | 選択されたすべてのスコープごとの1エントリ。 |
| `scopes[].backend` | 文字列 | スコープに使用される検索タイプ: `basic`、`advanced`、または`zoekt`。`status`が`ok`の場合に存在します。 |
| `scopes[].name` | 文字列 | 検索スコープ名。 |
| `scopes[].pagination` | オブジェクト | `status`が`ok`の場合に存在します。スコープに返された結果よりも多くの結果がある場合、`has_more`は`true`になります。 |
| `scopes[].reason` | オブジェクト | `status`が`ok`でない場合に存在します。`code`は、`not_available_for_search_type`、`not_available_for_target`、`search_type_error`、`invalid_search`、`search_failed`、`timeout`、`rate_limited`、または`limit_reached`のいずれかです。 |
| `scopes[].result_count` | 整数 | スコープからの結果数。`status`が`ok`の場合に存在します。 |
| `scopes[].status` | 文字列 | `ok`、`unavailable`、`skipped`、または`error`のいずれか。`unavailable`は、次の3つのうちのいずれかを意味します。検索タイプまたはターゲットがそのスコープをサポートしていません。検索バックエンドがリクエストを拒否しました（例: Zoektプロジェクトの制限）。そのスコープへのアクセス権がありません。`skipped`は、合計の`limit`に最初に達したことを意味します。`error`は、検索が失敗した（`search_failed`）、無効だった（`invalid_search`）、タイムアウトした（`timeout`）、または検索レート制限に達した（`rate_limited`）ことを意味します。他のスコープは結果を保持します。 |
| `target` | オブジェクト | 検索ターゲット。 |
| `target.full_path` | 文字列 | ターゲットのフルパス。 |
| `target.id` | 整数 | ターゲットID。 |
| `target.token` | 文字列 | ターゲットのエンティティトークン。 |
| `target.type` | 文字列 | `Project`または`Group`。 |
| `truncated` | ブール値 | すべてのスコープが使い果たされる前に合計制限に達したか、スコープに`per_scope`より多くの結果があるかどうか。 |
| `version` | 文字列 | Grepレスポンス契約バージョン。 |

ファイルは、`project_id`、`project_path`、`path`、`branch`、`commit_sha`を持つ`reference`を使用します。`branch`は、高度な検索とZoektの結果のデフォルトブランチです。`commit_sha`は、高度な検索結果のインデックス化されたコミットであり、それ以外の場合は`null`です。コミットは、`project_id`、`project_path`、`sha`を持つ`reference`を使用します。マージリクエストは、グローバルデータベースの`id`、`iid`、`project_path`を持つ`reference`を使用します。作業アイテムは、グローバルデータベースの`id`、`iid`、`project_path`を持つ`reference`を使用します。グループレベルの作業アイテムには、`project_path`ではなく`namespace_path`があります。ノートは、グローバルデータベースの`id`と、それが属するものに対する`noteable_reference`を持つ`reference`を使用します。たとえば、マージリクエストの場合は`example-group/example-project!42`、作業アイテムの場合は`example-group/example-project#7`、コミットの場合は`example-group/example-project@e79b2dc8c2cca1ed93c8c760dfa89b8e47ed1720`です。マージリクエストと作業アイテムのノートには、`noteable`トークンもあります（例: `MergeRequest[42]`）。スニペットやデザインなど、他の注釈対象のノートには`id`のみがあります。ブランチは、`project_id`、`project_path`、`name`を持つ`reference`を使用します。他のエンティティは、グローバルデータベースの`id`を使用した参照を使用します。

リクエスト例: 

```shell
curl --request GET \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/orbit/grep?search=search%20term&project_id=1&scopes=merge_requests,blobs,notes&limit=2&per_scope=2"
```

レスポンス例: 

```json
{
  "version": "1.2.0",
  "request": {"search": "search term", "limit": 2, "per_scope": 2},
  "target": {"type": "Project", "id": 1, "token": "Project[1]", "full_path": "example-group/example-project"},
  "scopes": [
    {"name": "merge_requests", "status": "ok", "backend": "advanced", "result_count": 1, "pagination": {"has_more": false}},
    {"name": "blobs", "status": "ok", "backend": "advanced", "result_count": 1, "pagination": {"has_more": true}},
    {"name": "notes", "status": "skipped", "reason": {"code": "limit_reached"}}
  ],
  "results": [
    {
      "scope": "merge_requests",
      "type": "MergeRequest",
      "id": 42,
      "token": "MergeRequest[42]",
      "reference": {"id": 42, "iid": 7, "project_path": "example-group/example-project"},
      "text": "Add scoped search",
      "state": "opened"
    },
    {
      "scope": "blobs",
      "type": "File",
      "id": null,
      "token": null,
      "reference": {"project_id": 1, "project_path": "example-group/example-project", "path": "README.md", "branch": "main", "commit_sha": "e79b2dc8c2cca1ed93c8c760dfa89b8e47ed1720"},
      "text": "README.md",
      "matches": [{"start_line": 3, "end_line": 5, "text": "A search term in context"}]
    }
  ],
  "result_count": 2,
  "truncated": true
}
```

`response_format=llm`の場合、エンドポイントはコンパクトな`text/plain`出力を返します:

```plaintext
orbit_grep version=1.2.0 target=Project[1] search="search term" scopes="merge_requests,blobs,notes" results=2 truncated=true
- MergeRequest[42] type=MergeRequest iid="7" project_path="example-group/example-project" state="opened" text="Add scoped search"
- File project_id="1" project_path="example-group/example-project" path="README.md" branch="main" commit_sha="e79b2dc8c2cca1ed93c8c760dfa89b8e47ed1720" type=File text="README.md"
! skipped scope=notes reason=limit_reached
```

## エンティティコンテキストを取得する {#retrieve-entity-context}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.6で[実験](../policy/development_stages_support.md)として[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/262223)されました。

{{< /history >}}

> [!warning]
> このエンドポイントは実験的機能です。リクエストとレスポンスの形式は、予告なく変更される可能性があります。

1つのトークンを、マージリクエスト、作業アイテム、CI/CDジョブ、CI/CDパイプライン、ブランチ、またはコミットの概要に解決します。必要に応じて、エンティティのグラフ近傍を付加します。

トークンの解決に到達するすべてのリクエストは、[`orbit_query`レート制限](#rate-limits)に対して1回カウントされます。これには、要約のみのリクエスト、`not_found`結果、展開エラー、Orbitが有効なグループを持たないユーザーに対する`403`レスポンスが含まれます。`400`で拒否されたリクエストはカウントされません。

[きめ細かい個人アクセストークン](../auth/tokens/fine_grained_access_tokens_rest.md)を使用する場合、`read_orbit`の権限だけでは不十分です。トークンには、次の権限も必要です:

- エンティティのプロジェクトまたはグループに対する`read_merge_request`または`read_work_item`。
- ジョブとジョブログの場合は、プロジェクトに対する`read_job`。
- パイプラインの場合は`read_pipeline`。
- 失敗したテストの場合は`read_pipeline_test_report`。
- パイプラインジョブの場合は`read_pipeline_job`。
- ブランチまたはコミットの場合は`read_branch`または`read_commit`。
- コミットの変更されたファイルとマージリクエストの場合は`read_commit_diff`と`read_commit_merge_request`。
- マージリクエストの変更されたファイルの場合は`download_code`。

これらがない場合、エンティティは`not_found`として返されます。パイプラインのステータスは`null`となり、読み取れないリンクされたアイテムは概要から除外されます。ディスカッションには、マージリクエストの場合は`read_merge_request_discussion`、エピックの場合は`read_epic_discussion`、その他の作業アイテムの場合は`read_issue_discussion`が必要です。これらがない場合、`discussions`は`null`になります。トークンのプロジェクトスコープは、エンティティの概要にのみ適用されます。グラフの展開は、名前付きクエリと同様に、ご自身のアクセス権によってフィルタリングされます。

```plaintext
POST /orbit/context
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ         | 必須 | 説明 |
|-------------------|--------------|----------|-------------|
| `tokens`          | 文字列配列 | はい      | 正確に1つのトークン。[トークン形式](#token-forms)を参照してください。 |
| `expand`          | ブール値      | いいえ       | `true`の場合、エンティティのグラフ近傍を付加します。デフォルトは`false`です。 |
| `response_format` | 文字列       | いいえ       | `raw`または`llm`のいずれか。デフォルトは`raw`です。 |

正確に1つの文字列を保持していない`tokens`配列、またはJSONブール値`true`もしくは`false`ではない`expand`の値は、`400 Bad Request`を返します。このエンドポイントには、JSONリクエストボディが必要です。

その他の失敗:

- `403 Forbidden`: Orbitがユーザーに対して利用できないか、Orbitが有効なグループがありません。
- `404 Not Found`: Orbitがインスタンスに設定されていません。
- `429 Too Many Requests`: `orbit_query`のレート制限を超えました。

### トークン形式 {#token-forms}

- `Type[id]`（例: `MergeRequest[123]`）。`id`はグローバルデータベースIDです。
- `gid://gitlab/<Type>/<id>`。
- `/groups/`配下のグループ作業アイテムURLを含む、このインスタンス上のマージリクエスト、イシュー、作業アイテム、ジョブ、パイプライン、またはコミットのURL。
- マージリクエストの場合は`path!iid`（例: `gitlab-org/gitlab!42`）。
- 作業アイテムの場合は`path#iid`（例: `gitlab-org/gitlab#7`）。パスはグループにすることもできます。
- `Epic[id]`、`gid://gitlab/Epic/<id>`、`/groups/gitlab-org/-/epics/5`のようなエピックURL、または`group&iid`（例: `gitlab-org&5`）。`id`はエピックIDです。
- `path`にあるプロジェクトのブランチの場合、またはその名前のブランチがない場合のコミットSHAの場合は`path@ref`（例: `gitlab-org/gitlab@main`）。

サポートされるタイプは`MergeRequest`、`WorkItem`、`Job`、`Pipeline`、`Branch`、`Commit`です。`Issue`は`WorkItem`のエイリアスであり、レスポンスには`WorkItem`が報告されます。エピックは、同様の方法でその作業アイテムに解決されます。レスポンスには`WorkItem`、作業アイテムのID、`work_item_type`の`epic`が報告され、展開は作業アイテムに対して実行されます。その他のタイプは`unsupported_type`を返します。

### レスポンス {#response}

成功した場合は[`200 OK`](rest/troubleshooting.md#status-codes)を返し、`response_format=raw`の場合、次のレスポンス属性を返します:

| 属性                           | タイプ         | 説明 |
|-------------------------------------|--------------|-------------|
| `entities`                          | オブジェクト配列 | 1つのトークンに対する1エントリ。 |
| `entities[].error.code`             | 文字列       | `invalid_token`、`unsupported_type`、または`not_found`。`found`が`false`の場合に存在します。 |
| `entities[].expansion`              | オブジェクト       | `expand`が`false`の場合、またはトークンが見つからなかった場合は`null`。それ以外の場合は、`query`に加えて`{"result": ...}`または`{"error": {"code": ...}}`。 |
| `entities[].expansion.query`        | オブジェクト       | 実行された、または実行されたであろう名前付きクエリ: `name`と`parameters`（`node_ids`と`limit`）。`expansion_unsupported_type`の場合は存在しません。 |
| `entities[].found`                  | ブール値      | エンティティが存在し、読み取ることができるかどうか。 |
| `entities[].id`                     | 文字列       | グラフ結果のノードIDと同じ形式のグローバルデータベースID、またはブランチ名もしくはコミットSHA。`iid`形式と`path@ref`形式の場合、`found`が`false`のときは`null`。`Type[id]`形式とGIDトークンの場合、送信されたID。 |
| `entities[].resolved_token`         | 文字列       | `Type[id]`形式のトークン、またはブランチもしくはコミットの場合は`path@ref`。`found`が`true`の場合のみ存在します。 |
| `entities[].summary`                | オブジェクト       | 見つかったエンティティの概要。`namespace_path`と`project_path`が含まれます。`project_path`は、グループ作業アイテムの場合は`null`です。他のフィールドを追加できます。 |
| `entities[].token`                  | 文字列       | 送信されたままのトークン。 |
| `entities[].type`                   | 文字列       | `MergeRequest`、`WorkItem`、`Job`、`Pipeline`、`Branch`、または`Commit`。`found`が`false`の場合は`null`。 |
| `version`                           | 文字列       | レスポンス契約バージョン、`1.4.0`。 |

概要には、次のフィールドが含まれます:

- マージリクエストの場合: タイトル、状態、作成者、ブランチ、ヘッドパイプラインのステータス、マージコミット、レビュアー、リンクされたイシュー、説明、差分を含む変更されたファイル、失敗したジョブ、ディスカッション。
- 作業アイテムの場合: タイトル、状態、ラベル、担当者、マイルストーン、リンクされたマージリクエスト、説明、ディスカッション。
- ジョブの場合: 名前、ステータス、ステージ、失敗理由、参照、コミット、パイプライン、マージリクエスト、失敗したテスト、ログ。
- パイプラインの場合: ステータス、参照、コミット、ソース、マージリクエスト、ジョブ、失敗したジョブ。ジョブは、子パイプラインからではなく、パイプライン自体から取得されます。
- ブランチの場合: ヘッドコミット、オープン中または最新のマージリクエスト、失敗したジョブを含む最新のパイプライン。
- コミットの場合: タイトル、説明、作成者、最新のパイプライン、それを含むマージリクエスト、変更されたファイル。

失敗したテストは、ジョブの[単体テストレポート](../ci/testing/unit_test_reports.md)から取得されます。ジョブのログは、ジョブスクリプトの出力の後に`after_script`の出力が続き、500文字を超える行は切り捨てられます。ログのサイズ制限は、要求されたジョブの場合は40KB、マージリクエスト、パイプライン、またはブランチの失敗したジョブごとに6KBであり、`after_script`の出力は最大でもその4分の1しか含まれません。一部が収まらない場合、進行状況出力などの数字やハッシュのみが異なる5行以上の連続は、最初の行と最後の行に折りたたまれ、収まる部分の末尾のみが保持されます。`...`は行が省略された場所を示し、要求されたジョブの場合、`summary.truncated`には`log`が含まれます。変更された行の範囲は新しいファイルの行番号を使用するため、削除はその後の行で報告され、これはファイルの末尾を1行超える場合があります。変更されたファイルは、削除された場合やその差分を読み取れなかった場合は`lines`がなく、バイナリや非常に大きいファイルなどで差分にテキスト行がない場合は`lines`が空になります。変更されたファイルの`diff`には最初の40行の差分があり、200行がマージリクエスト全体でファイル順に共有されます。削除、生成、バイナリ、非常に大きいファイル、および予算を使い果たした後のファイルでは存在しません。切り捨てられた差分は`... N more diff lines`で終わり、`summary.truncated`には`diffs`が含まれます。

リストには制限があり、読み取ることができるレコードのみが含まれます。`summary.truncated`は、切り捨てられたリストの名前を含む配列です（例: `["reviewers"]`）。リストが切り捨てられていない場合は空です。失敗したテストが切り捨てられたマージリクエストの失敗したジョブには、`truncated: ["failed_tests"]`があります。`linked_issues`と`linked_merge_requests`のエントリはIDで順序付けられ、`type`、`id`（文字列）、`token`、`relation`（`CLOSES`）、`iid`、`project_path`、`title`があります。ルックアップが開始された後のすべての失敗は、レコードが欠落しているか読み取れないかにかかわらず、同じ`not_found`エラーを返します。

### 展開 {#expansion}

`expand`の場合、リクエストは、`context_for_review`、`context_for_issue`、または`context_for_job`の名前付きクエリを使用して、最大で1つのグラフクエリを実行します。その他のタイプは`expansion_unsupported_type`を返します。1つのクエリを実行するリクエストは、1つのクエリとして課金されます。展開の失敗が概要を失敗させることはありません。

`expansion.query`には、クエリの`name`と`parameters`があります。これは、クエリが実行されなかった場合を含め、`expansion_unsupported_type`を除くすべての結果およびエラーに存在します。`outside_graph_scope`の後、再実行は課金されますが、何も返しません。

`expansion.error.code`は、次のいずれかです:

- `expansion_unsupported_type`: タイプに展開クエリがありません。
- `outside_graph_scope`: エンティティが、クエリ可能なグラフの部分の外にあります。これは、レポーター以上でないグループ、またはOrbitがオンになっていないグループです。クエリは実行されず、何も課金されません。
- `billing_namespace_required`: このエラーには、`message`、設定への`deep_link`、選択できるグループである`candidates`もあります。これは、`POST /api/v4/orbit/query/:name`の`422`レスポンスと一致します。
- `quota_exhausted`、`timeout`、または`execution_error`。

グラフ結果の`pagination.truncated`が`false`の場合、中心ノードが欠落していることは、エンティティに読み取り可能な近傍がないことを意味します。それ以外の場合は、不明として扱います。

リクエスト例: 

```shell
curl --request POST \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --header "Content-Type: application/json" \
  --data '{"tokens": ["example-group/example-project#42"], "expand": true}' \
  --url "https://gitlab.example.com/api/v4/orbit/context"
```

レスポンス例: 

```json
{
  "version": "1.4.0",
  "entities": [
    {
      "token": "example-group/example-project#42",
      "resolved_token": "WorkItem[1042]",
      "type": "WorkItem",
      "id": "1042",
      "found": true,
      "summary": {
        "namespace_path": "example-group",
        "project_path": "example-group/example-project",
        "title": "Add search filters",
        "state": "opened",
        "iid": 42,
        "work_item_type": "issue",
        "web_url": "https://gitlab.example.com/example-group/example-project/-/work_items/42",
        "labels": ["backend"],
        "assignees": [{"id": 7, "username": "alex_smith", "name": "Alex Smith"}],
        "milestone": null,
        "linked_merge_requests": [
          {
            "type": "MergeRequest",
            "id": "2051",
            "token": "MergeRequest[2051]",
            "relation": "CLOSES",
            "iid": 17,
            "project_path": "example-group/example-project",
            "title": "Add filter options to search"
          }
        ],
        "description": "Add filters for labels and milestones to the search page.",
        "discussions": [],
        "truncated": []
      },
      "expansion": {
        "query": {
          "name": "context_for_issue",
          "parameters": {"node_ids": [1042], "limit": 100}
        },
        "result": {
          "format_version": "6.0.0",
          "query_type": "neighbors",
          "nodes": [
            {"type": "WorkItem", "id": "1042", "title": "Add search filters"},
            {"type": "MergeRequest", "id": "2051", "iid": 17}
          ],
          "edges": [
            {"from": "MergeRequest", "from_id": "2051", "to": "WorkItem", "to_id": "1042", "type": "CLOSES"}
          ],
          "pagination": {"has_more": false, "truncated": false}
        }
      }
    }
  ]
}
```

`response_format=llm`の場合、レスポンスは`text/plain`です。各エンティティは、スカラーフィールドから始まり、説明などの長いブロックの前に、インデントされた`graph:`ラベルの下にTOON形式のグラフが続きます。ノードのないグラフは省略され、失敗した展開は単一の`graph_error=<code>`行になります。エンティティ内のリストが切り捨てられた場合、エンティティには、不完全なリストの名前を示す`truncated=`行がスカラーフィールドの直後に含まれます（例: `truncated=reviewers,changed_files`）。失敗したテストが切り捨てられた失敗したジョブには、独自の`truncated=failed_tests`行があります。

## クエリを実行する {#run-a-query}

Orbitに対してGQLクエリを実行します。

```plaintext
POST /orbit/query
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ   | 必須 | 説明 |
|-------------------|--------|----------|-------------|
| `query`           | 文字列 | はい      | GQLクエリテキスト。[Orbitクエリ言語](https://docs.gitlab.com/orbit/queries/query-language/)を参照してください。 |
| `response_format` | 文字列 | いいえ       | `raw`、`llm`、`gql`のいずれかを指定します。デフォルトは`raw`です。 |
| `source_type`     | 文字列 | いいえ       | GitLab UIからのリクエストのサブタイプ。`code_intelligence`のみが効果を持ちます。APIは、GitLab UIセッションから来ないリクエストに対しては、この属性を無視します。 |

成功した場合、[`200 OK`](rest/troubleshooting.md#status-codes)を返します。`response_format=raw`の場合、レスポンスは`result`、`query_type`、`row_count`を持つJSONオブジェクトです。また、Orbitがそれらを返す場合は`raw_query_strings`もあります。`llm`と`gql`の場合、レスポンスは`text/plain`です。クエリの例については、[Orbitクエリ](https://docs.gitlab.com/orbit/queries/)を参照してください。

### クエリエラー {#query-errors}

`POST /orbit/query`と`POST /orbit/query/:name`は、これらのエラーを返す場合があります。Orbitがクエリエラーを報告する場合、本文は`code`と`message`を持つJSONです。

| ステータス                     | 原因 |
|----------------------------|-------|
| `400 Bad Request`          | リクエストが無効であるか、クエリがコンパイルされないか、検証に失敗します。クエリエラーの場合、`code`は`compile_error`、`validation_error`、または`invalid_request`です。 |
| `401 Unauthorized`         | リクエストに有効なトークンがありません。 |
| `402 Payment Required`     | Orbitクレジットが使い切られています。JSON本文には、`code` `quota_exhausted`、`message`、および`reason` `GITLAB_CREDITS_EXHAUSTED`があります。 |
| `403 Forbidden`            | Orbitがユーザーに対して利用できないか、Orbitが有効なグループがありません。 |
| `404 Not Found`            | Orbitがインスタンスに設定されていません。 |
| `422 Unprocessable Entity` | GitLab.comでは、Orbitの課金用にデフォルトグループを選択する必要があります。JSON本文には、`code` `billing_namespace_required`、`message`、設定への`deep_link`、選択できるグループである`candidates`があります。 |
| `429 Too Many Requests`    | [Orbitクエリのレート制限](#rate-limits)を超えました。 |
| `502 Bad Gateway`          | Orbitがクエリを実行できなかったか、Orbitへの接続が失敗しました。本文は、`code` `execution_error`もしくは`internal_error`を持つJSONであるか、接続が失敗した場合はプレーンテキストです。 |
| `504 Gateway Timeout`      | クエリが時間内に完了しませんでした。Orbitがそれを報告する場合、`code`は`timeout`です。 |

## 名前付きクエリを実行する {#run-a-named-query}

名前付きクエリを実行します。Orbitはその名前付きクエリをサーバー上で定義しているため、クエリ言語とスキーマと同期を保ちます。プログラムから使用する場合は、`POST /orbit/query`の代わりにこのエンドポイントを使用してください。

名前付きクエリを一覧表示するには、GraphQLフィールド[`Query.orbit.queryTemplates`](graphql/reference/objects.md#orbit)を使用します。各クエリテンプレートには、`name`、`description`、および実行するGQLの`query`があります。クエリテンプレートの`name`を、パス内の`:name`として渡します。

```plaintext
POST /orbit/query/:name
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ   | 必須 | 説明 |
|-------------------|--------|----------|-------------|
| `name`            | 文字列 | はい      | 名前付きクエリの名前。 |
| `parameters`      | ハッシュ   | いいえ       | 名前付きクエリのパラメータ。デフォルトは`{}`です。 |
| `response_format` | 文字列 | いいえ       | `raw`、`llm`、`gql`のいずれかを指定します。デフォルトは`raw`です。 |
| `source_type`     | 文字列 | いいえ       | GitLab UIからのリクエストのサブタイプ。`code_intelligence`のみが効果を持ちます。APIは、GitLab UIセッションから来ないリクエストに対しては、この属性を無視します。 |

リクエスト本文は、`Content-Type: application/json`ヘッダーを付けてJSONとして送信してください。他のリクエスト本文は`400 Bad Request`を返します。

成功した場合は[`200 OK`](rest/troubleshooting.md#status-codes)を返し、`POST /orbit/query`と同じレスポンスを返します。このエンドポイントは、`POST /orbit/query`と同じ[エラー](#query-errors)を返す場合があります。

リクエスト例: 

```shell
curl --request POST \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --header "Content-Type: application/json" \
  --data '{"parameters": {"entity": "User", "node_ids": [1], "limit": 50}}' \
  --url "https://gitlab.example.com/api/v4/orbit/query/expand_neighbors"
```

## スキル {#skills}

{{< history >}}

- GitLab 19.5で[導入](https://gitlab.com/gitlab-org/orbit/knowledge-graph/-/work_items/1063)されました。

{{< /history >}}

スキルエンドポイントには、`read_api`または`ai_workflows`スコープでの認証が必要です。Orbitライセンスをチェックしないため、利用できないスキルは`403 Forbidden`ではなく`404 Not Found`を返します。次の場合、レスポンスは`Skills are not available`というメッセージとともに`404 Not Found`になります:

- OrbitサービスがスキルRPCのない古いバージョンである場合。
- Orbitサービスがインスタンスに設定されていない場合。GitLab Self-Managedでは、これは`gitlab.yml`内の`orbit.enabled`によって制御されます。
- 現在のユーザーが、トップレベルグループでOrbitがオンになっているグループでレポーターロール以上を持っていない場合。管理者モードの管理者と監査担当者は、このロール要件が免除されます。

これらの場合、Orbit CLIは組み込みのローカルスキルを使用します。

スキル名は小文字または数字で始まり、小文字、数字、ハイフンのみを含む必要があります。それ以外の値は`400 Bad Request`を返します。

### デプロイ済みのすべてのスキルを一覧表示する {#list-all-deployed-skills}

接続されているOrbitサービスでデプロイされたOrbitスキルを一覧表示します。

```plaintext
GET /orbit/skills
```

このリクエストには属性がありません。

成功した場合は、[`200 OK`](rest/troubleshooting.md#status-codes)と以下のレスポンス属性が返されます。

| 属性 | タイプ | 説明 |
| --------- | ---- | ----------- |
| `server_version` | 文字列 | デプロイされたOrbitサービスのバージョン。 |
| `skills` | オブジェクト配列 | デプロイされたスキル。 |
| `skills[].compatibility` | 文字列 | スキルマニフェストからの環境要件。 |
| `skills[].description` | 文字列 | スキルマニフェストからの説明。 |
| `skills[].name` | 文字列 | スキル名。 |
| `skills[].version` | 文字列 | マニフェストからのスキルバージョン。 |

レスポンスには、並べ替えられたスキル名とバージョンから派生した`ETag`ヘッダーと、`private, max-age=0, must-revalidate`に設定された`Cache-Control`ヘッダーが含まれます。リストを再検証するには、`If-None-Match`リクエストヘッダーに`ETag`の値を送信してください。一致する値は、レスポンス本文なしで`304 Not Modified`を返します。

リクエスト例: 

```shell
curl --request GET \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/orbit/skills"
```

レスポンス例: 

```json
{
  "skills": [
    {
      "name": "orbit",
      "version": "0.29.0",
      "description": "Use Orbit to search code and query GitLab data.",
      "compatibility": "Requires Orbit CLI"
    }
  ],
  "server_version": "0.31.0"
}
```

### デプロイ済みのスキルを取得する {#retrieve-a-deployed-skill}

完全なデプロイ済みOrbitスキルツリーを取得します。

```plaintext
GET /orbit/skills/:name
```

サポートされている属性は以下のとおりです: 

| 属性 | タイプ | 必須 | 説明 |
| --------- | ---- | -------- | ----------- |
| `name` | 文字列 | はい | スキル名。 |

成功した場合は、[`200 OK`](rest/troubleshooting.md#status-codes)と以下のレスポンス属性が返されます。

| 属性 | タイプ | 説明 |
| --------- | ---- | ----------- |
| `compatibility` | 文字列 | スキルマニフェストからの環境要件。 |
| `files` | オブジェクト配列 | スキルツリー内のファイル。 |
| `files[].content` | 文字列 | UTF-8のファイルコンテンツ。 |
| `files[].path` | 文字列 | スキルルートからの相対正規化パス。 |
| `files[].sha256` | 文字列 | ファイルコンテンツのSHA-256ハッシュ。 |
| `name` | 文字列 | スキル名。 |
| `server_version` | 文字列 | デプロイされたOrbitサービスのバージョン。 |
| `version` | 文字列 | スキルバージョン。 |

レスポンスには、次のヘッダーが含まれます:

| ヘッダー | 説明 |
| ------ | ----------- |
| `Cache-Control` | `private, max-age=0, must-revalidate`に設定します。 |
| `ETag` | `"<version>"`に設定します。 |

キャッシュされたスキルツリーを再検証するには、`If-None-Match`リクエストヘッダーに現在の`ETag`の値を送信してください。一致する値は、レスポンス本文なしで`304 Not Modified`を返します。

リクエスト例: 

```shell
curl --request GET \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/orbit/skills/orbit"
```

レスポンス例: 

```json
{
  "name": "orbit",
  "version": "0.29.0",
  "compatibility": "Requires Orbit CLI",
  "server_version": "0.31.0",
  "files": [
    {
      "path": "SKILL.md",
      "sha256": "93f2655e8772217e4aa8c8fbe3ad0c1f36b2bdf4a63f9f6e2f6d89a3b01da9f8",
      "content": "# Orbit skill\n"
    }
  ]
}
```

スキルが存在しない場合、エラーメッセージに既知のスキル名を含む`404 Not Found`を返します。

### デプロイ済みスキルのメタデータを確認する {#check-deployed-skill-metadata}

ファイルを取得せずに、デプロイされたスキルのIDとキャッシュヘッダーを確認します。

```plaintext
HEAD /orbit/skills/:name
```

サポートされている属性は以下のとおりです: 

| 属性 | タイプ | 必須 | 説明 |
| --------- | ---- | -------- | ----------- |
| `name` | 文字列 | はい | スキル名。 |

成功した場合は[`200 OK`](rest/troubleshooting.md#status-codes)と、`GET /orbit/skills/:name`と同じ`ETag`および`Cache-Control`ヘッダーを返し、レスポンス本文はありません。

リクエスト例: 

```shell
curl --head \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/orbit/skills/orbit"
```

### デプロイ済みのスキルファイルを取得する {#retrieve-a-deployed-skill-file}

デプロイされたスキルから1つのファイルを、生のUTF-8テキストとして取得します。このルートを使用して、`SKILL.md`を直接取得するか、同じスキルツリー内のファイルへの相対リンクをたどってください。

```plaintext
GET /orbit/skills/:name/*path
```

サポートされている属性は以下のとおりです: 

| 属性 | タイプ | 必須 | 説明 |
| --------- | ---- | -------- | ----------- |
| `name` | 文字列 | はい | スキル名。 |
| `path` | 文字列 | はい | スキルルートからの相対ファイルパス（例: `references/usage.md`）。 |

成功した場合は[`200 OK`](rest/troubleshooting.md#status-codes)を、JSONオブジェクトではなくファイルコンテンツとして返します。Markdownファイル（`.md`）のコンテンツタイプは`text/markdown; charset=utf-8`です。他のファイルのコンテンツタイプは`text/plain; charset=utf-8`です。このエンドポイントは、スキルファイルをHTMLとして返すことはありません。スキルマニフェストに記載されている正確なパスのみが利用可能です。不明なパスは`404 Not Found`を返します。`.`セグメントを含むパスは`404 Not Found`を返します。`..`セグメントを含むパスは`400 Bad Request`を返します。不正な形式のパスは`400 Bad Request`を返す場合があります。APIのエラーレスポンスは、生のファイルコンテンツではなくJSONです。パストラバーサルミドルウェアによってブロックされたリクエストは、プレーンテキストのエラーを返す場合があります。

レスポンスには、ファイルのSHA-256から生成された強い`ETag`と、`private, max-age=0, must-revalidate`に設定された`Cache-Control`ヘッダーが含まれます。ファイルが変更されていない場合に`304 Not Modified`を受信するには、`If-None-Match`に`ETag`を送信してください。`HEAD`は、本文なしで同じヘッダーを返します。

リクエスト例: 

```shell
curl --request GET \
  --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/orbit/skills/orbit/SKILL.md"
```

レスポンス例: 

```markdown
# Orbit skill
```
