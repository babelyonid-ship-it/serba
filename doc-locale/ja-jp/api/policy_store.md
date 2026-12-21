---
stage: Security Risk Management
group: Security Policies
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: 組織とグループのポリシーストアに保存されるセキュリティポリシーを管理するためのREST API。
title: ポリシーストアAPI
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.3で`security_policies_v2`[機能フラグ](../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/606971)されました。デフォルトでは無効になっています。これは[実験的機能](../policy/development_stages_support.md)です。
- カタログエンドポイント:
  - GitLab 19.4で認証が必須になるように[変更](https://gitlab.com/gitlab-org/gitlab/-/work_items/598030)されました。
  - `environment_advanced`トリガーと`deployment_promoted`トリガーがGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/252841)されました。
  - `set_setting`アクションがGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/630210)されました。
  - `project.before_settings_update`、`project.after_create`、`project.after_transfer`トリガーと`[].kind`トリガー属性がGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/634898)されました。
  - `ai_agent.before_tool_call`トリガーと`ask_user`アクションがGitLab 19.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/643202)されました。
- ポリシーエンドポイント:
  - GitLab 19.4でポリシーをデータベースに永続化するように[変更](https://gitlab.com/gitlab-org/gitlab/-/work_items/604367)されました。
  - `policy_rego`応答属性がGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/616505)されました。
  - `scope_dimensions`応答属性がGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/623359)されました。
  - `violation_details`応答属性がGitLab 19.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/634898)されました。
- `lifecycle_state`フィルターがGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253089)されました。
- ポリシーの作成および更新エンドポイント:
  - `rules`と`actions`の制限がGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/612905)されました。
  - Regoバリデーションが、GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/618556)されました。
  - トリガーのコンテキストに対するルールバリデーションが、GitLab 19.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/634898)されました。
- グループエンドポイントが、GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/254842)されました。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。この機能はテストには利用できますが、本番環境での使用には適していません。

このAPIを使用して、ポリシーストアで[セキュリティポリシー](../user/application_security/policies/_index.md)を作成します。ポリシーは組織に属し、単一のトリガーに応答し、その動作を構成するルールとアクションを備えています。

これらのエンドポイントは、以下のすべてが真の場合にのみ利用可能です:

- `security_policies_v2`機能フラグが有効になっている場合。
- 管理者が、**管理者** > **設定** > **セキュリティとコンプライアンス**でインスタンスのポリシー保存実験を有効にしている。
- 組織エンドポイントについては、組織がオプトインしている必要があります。
- グループエンドポイントについては、トップレベルグループがオプトインしている必要があります。

機能フラグ、インスタンス設定、または組織のオプトインがtrueでない場合、エンドポイントは`404 Not Found`を返します。インスタンスがセキュリティオーケストレーションポリシーのライセンスを持っていない場合、またはグループがオプトインしていない場合、`403 Forbidden`を返します。

## カタログ {#catalogs}

カタログエンドポイントは、ポリシーの構築元を記述し、対象となるすべての呼び出し元に同じ静的コンテンツを返します。呼び出し元は、その組織が`security_policies_v2`機能フラグを有効にしている認証済みユーザーである必要があります。これが真でない場合、エンドポイントは`404 Not Found`を返します。

### すべてのトリガーを一覧表示 {#list-all-triggers}

ポリシーが応答できるすべてのトリガーを一覧表示します。

```plaintext
GET /security/policy_store/triggers
```

成功した場合、[`200 OK`](rest/troubleshooting.md#status-codes)と次のレスポンス属性を返します: 

| 属性 | タイプ   | 説明 |
| --------- | ------ | ----------- |
| `[].id`   | 文字列 | ポリシーを作成する際に`trigger_type`として使用される、トリガーのID。 |
| `[].name` | 文字列 | トリガーの表示名。 |
| `[].kind` | 文字列 | `gate`または`event`のいずれか。`gate`トリガーは変更前に評価され、変更を停止できます。`event`トリガーは変更後に評価され、変更を停止できません。 |

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/security/policy_store/triggers"
```

レスポンス例: 

```json
[
  { "id": "deployment_requested", "name": "Deployment requested", "kind": "gate" },
  { "id": "environment_advanced", "name": "Environment advanced", "kind": "gate" },
  { "id": "deployment_promoted", "name": "Deployment promoted", "kind": "gate" },
  { "id": "project.before_settings_update", "name": "Project settings change requested", "kind": "gate" },
  { "id": "project.after_create", "name": "Project created", "kind": "event" },
  { "id": "project.after_transfer", "name": "Project transferred", "kind": "event" },
  { "id": "ai_agent.before_tool_call", "name": "AI agent tool call requested", "kind": "gate" }
]
```

### すべてのアクションを一覧表示 {#list-all-actions}

ポリシーが実行できるすべてのアクションを一覧表示します。

```plaintext
GET /security/policy_store/actions
```

成功した場合、[`200 OK`](rest/troubleshooting.md#status-codes)と次のレスポンス属性を返します: 

| 属性 | タイプ   | 説明 |
| --------- | ------ | ----------- |
| `[].id`   | 文字列 | アクションのID。 |
| `[].name` | 文字列 | アクションの表示名。 |

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/security/policy_store/actions"
```

レスポンス例: 

```json
[
  { "id": "block", "name": "Block" },
  { "id": "require_approval", "name": "Require approval" },
  { "id": "set_setting", "name": "Set project setting" },
  { "id": "log_audit_trail", "name": "Log audit trail" },
  { "id": "ask_user", "name": "Ask user" }
]
```

### すべてのルールタイプを一覧表示 {#list-all-rule-kinds}

ポリシーの構成要素となるすべてのルール種別を一覧表示します。

```plaintext
GET /security/policy_store/rules
```

成功した場合、[`200 OK`](rest/troubleshooting.md#status-codes)と次のレスポンス属性を返します: 

| 属性 | タイプ   | 説明 |
| --------- | ------ | ----------- |
| `[].id`   | 文字列 | ルールタイプのID。 |
| `[].name` | 文字列 | ルールタイプの表示名。 |

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/security/policy_store/rules"
```

レスポンス例: 

```json
[
  { "id": "custom", "name": "Custom" },
  { "id": "calendar", "name": "Calendar" },
  { "id": "environment", "name": "Environment" },
  { "id": "setting_validation", "name": "Project setting validation" }
]
```

## ポリシー属性 {#policy-attributes}

組織エンドポイントとグループエンドポイントは、同じポリシースコープ、ルール、アクション、応答属性を使用します。

### ポリシースコープ属性 {#policy-scope-attributes}

`policy_scope`は1つ以上の基準を保持し、`match_mode`がそれらの組み合わせ方を制御します。基準は、整数として、または`id`キーを持つオブジェクトとしてIDを指定します。GitLabはIDを重複排除してソートするため、作成順序によってコンパイルされたプログラムが変更されることはありません。

| 属性 | タイプ | 説明 |
| --------- | ---- | ----------- |
| `application` | オブジェクト | アプリケーションセキュリティ属性IDの`including`と`excluding`リスト。 |
| `business_impact` | オブジェクト | ビジネス影響セキュリティ属性IDの`including`と`excluding`リスト。 |
| `business_unit` | オブジェクト | ビジネスユニットセキュリティ属性IDの`including`と`excluding`リスト。 |
| `compliance_frameworks` | 配列 | プロジェクトが持つ必要のあるコンプライアンスフレームワークのID。`including`と`excluding`ではなく、リストを直接受け取ります。 |
| `exposure` | オブジェクト | 露出セキュリティ属性IDの`including`と`excluding`リスト。 |
| `groups` | オブジェクト | グループIDの`including`と`excluding`リスト。 |
| `match_mode` | 文字列 | `all`または`any`のいずれか。`all`の場合、すべての基準が一致する必要があります。`any`の場合、1つの一致で十分です。それ以外の値を指定すると`400 Bad Request`が返されます。 |
| `projects` | オブジェクト | プロジェクトIDの`including`と`excluding`リスト。`excluding`は`{"type": "personal"}`と`{"type": "archived"}`も受け入れ、これらはその種類のすべてのプロジェクトを除外します。 |

例: 

```json
{
  "match_mode": "any",
  "compliance_frameworks": [{ "id": 5 }],
  "projects": { "including": [12, 34], "excluding": [{ "type": "archived" }] },
  "groups": { "including": [{ "id": 7 }] }
}
```

GitLabがIDとして読み取れない値は`400 Bad Request`を返します。これは、数値でない値、および1から9223372036854775807の範囲外の数値に適用されます。`"42"`のような数値の文字列は、検証前に整数に変換されます。各IDリストは最大100件のエントリを受け付けます。この上限を超えるリストを指定すると`400 Bad Request`が返されます。

これらのエッジケースは、それぞれが想定とは異なる形でポリシーのスコープを決定するため、知っておく価値があります:

- `including`リストでIDが指定されていない場合、その基準には何も一致しません。`match_mode: all`の場合、ポリシーはどのプロジェクトにも適用されません。`match_mode: any`の場合、別の基準が依然として一致する可能性があります。
- `excluding`リストでIDが指定されていない場合、何も除外されません。
- 認識されない条件キーを指定すると`400 Bad Request`が返されます。上記の表に記載されているキーのみが受け付けられます。

### ルールおよびアクション属性 {#rule-and-action-attributes}

`rules`と`actions`は配列です。各エントリには次の属性があります:

| 属性 | タイプ           | 必須 | 説明 |
| --------- | -------------- | -------- | ----------- |
| `type`    | 文字列         | はい      | ルールの場合、[すべてのルールタイプを一覧表示](#list-all-rule-kinds)によって返されるIDのいずれか。アクションの場合、[すべてのアクションを一覧表示](#list-all-actions)によって返されるIDのいずれか。 |
| `value`   | 文字列またはハッシュ | いいえ       | エントリが作用する対象。`custom`ルールはRegoソースを文字列として受け取ります。それ以外のすべてのルールはハッシュを取り、すべてのアクションも同様です。`setting_validation`ルールは、評価コンテキストに指定された設定が含まれていないプロジェクトでは違反を報告しません。 |

各配列は最大5件のエントリを受け付け、各エントリはシリアライズ時に最大4096バイトまでです。サイズが大きすぎるエントリに対するエラーは、たとえば`rules has an entry exceeding maximum size of 4096 bytes at 0`のように各位置を示します。エントリを空白にすることはできません。空のエントリを指定すると`400 Bad Request`が返され、エラーはたとえば`rules[0] is blank`のように各空の位置を示します。

`custom`ルールのRego、およびすべてのルールがマージされる`policy_rego`モジュールは、パースできる必要があります。パースできない`custom`ルールは`400 Bad Request`を返します。エラーはルールの位置を示し、`value`で送信したRego内の行と列を含むエンジンのメッセージを含みます。例: ``rules[0] is invalid: error: expecting `}` while parsing object (at line:column)``。すべてのルールがマージされた後、`policy_rego`モジュールもパースされます。各ルールはすでに個別にパースされているため、このステージでの失敗はポリシーエンジンの不具合として扱われます。リクエストは`500 Internal Server Error`を返し、ポリシーは保存されず、不具合はエラートラッキングに報告されます。

GitLabは、ポリシーの`trigger_type`のコンテキストに対して`custom`ルールと`setting_validation`ルールもチェックします。コンテキストに含まれないパスを制約するルール、またはそのパスに対して型が間違っている値を制約するルールは、`400 Bad Request`を返します。エラーはルールの位置を示します。例: `rules[0] is invalid: details path "project.settings.visibility" expected value ...`。`trigger_type`のみを変更する更新では、保存済みのルールを新しいトリガーのコンテキストに対してチェックするため、同様に拒否される場合があります。

`set_setting`アクションを持つポリシーは、そのルールが期待する値を書き込みます。`violation`ルールはそれぞれ、[カスタムルールの違反詳細](#violation-details-in-custom-rules)で説明されているように、`path`と`expected`の値を、実行時に計算するのではなく定数として指定する必要があります。ルールがパスに対する期待値を指定していない場合、または2つのルールが1つのパスに対して異なる値を期待している場合、リクエストは`400 Bad Request`を返します。例: `rules name no expected value for project.settings.squash_option`。`set_setting`アクションを追加する更新では、保存済みのルールも同様にチェックされます。

`ask_user`アクションには`ai_agent.before_tool_call`トリガーが必要です。それ以外のトリガーでは、リクエストは`400 Bad Request`を返します。例: `action type ask_user requires trigger_type ai_agent.before_tool_call`。`ai_agent.before_tool_call`トリガーは`block`アクションと`ask_user`アクションのみを受け付けます。それ以外のアクションは`400 Bad Request`を返します。例: `action type set_setting cannot be used with trigger_type ai_agent.before_tool_call`。ツール呼び出しポリシーが他のモードではブロックも質問も行わないため、`ai_agent.before_tool_call`トリガーのポリシーは`enforce`モードである必要があります。`mode`はデフォルトで`warn`になるため、作成時には`mode`を`enforce`に設定してください。別のモードのポリシー、または`mode`を変更する更新、あるいは別のモードでこのトリガーにポリシーを移動する更新は`400 Bad Request`を返します。例: `trigger_type ai_agent.before_tool_call requires mode enforce`。

`Content-Type: application/json`ヘッダーとともに、`rules`と`actions`をJSONとして送信します。フォームエンコードされたボディは両方の配列を運ぶことができますが、一方のすべての値は文字列として到着するため、文字列ではない`value`はそのように表現することはできません。

#### カスタムルールの違反詳細 {#violation-details-in-custom-rules}

`custom`ルールが報告する各`violation`エントリは、次のキーを持つ`details`オブジェクトを保持できます:

| キー        | タイプ   | 必須 | 説明 |
| ---------- | ------ | -------- | ----------- |
| `path`     | 文字列 | いいえ       | 違反に関するドット区切りのコンテキストパス。例: `project.settings.visibility`。 |
| `expected` | any    | いいえ       | `path`に対する準拠した値。 |
| `actual`   | any    | いいえ       | ポリシーが評価されたときの`path`の値。 |

例: 

```rego
package governance

violation contains {"msg": msg, "details": {"path": "project.settings.visibility", "expected": "private", "actual": actual}} if {
  actual := input.project.settings.visibility
  actual != "private"
  msg := "Project visibility must be private"
}
```

ポリシーを保存すると、GitLabはRegoを評価することなく`path`と`expected`を読み取り、それらを`violation_details`として返します。GitLabは、ルールがリテラルとして値を書き込んでいる場合、またはルール本体がリテラルを代入する変数として値を書き込んでいる場合にのみ、その値を読み取ります。`path`を計算するルールは、`violation_details`にエントリを追加しません。`expected`を計算するルールは、`expected`のないエントリを追加します。

ルールは`details`を必須としません。`project.before_settings_update`トリガーでは、GitLabは`details.path`を使用して違反がどの設定に関するものかを決定します。エラーなく評価された`warn`モードまたは`enforce`モードのポリシーは、変更が違反で指定された設定を変更する場合にのみ、設定変更に対して作用します:

- `details.path`が`project.settings.<setting>`である違反は、ルールがパスをリテラルとして書き込んでいるか計算しているかにかかわらず、その設定を指定します。
- そのようなパスを持たない違反は、ポリシーの`violation_details`内のすべての`project.settings.<setting>`パスを指定します。`violation_details`が`null`の場合、違反は変更が修正するすべての設定を指定します。

その結果、ポリシーの違反が`project.settings`パスを報告せず、その`violation_details`がそのようなパスを含まない配列である場合、ポリシーは設定変更に対してブロックも警告も行いません。

### レスポンス属性 {#response-attributes}

ポリシーエンドポイントは次の属性を返します:

| 属性           | タイプ            | 説明 |
| ------------------- | --------------- | ----------- |
| `actions`           | 配列           | ポリシーが実行するアクション。 |
| `created_at`        | 文字列          | ポリシーが作成された日付と時刻。 |
| `description`       | 文字列          | ポリシーの説明。 |
| `id`                | 整数         | ポリシーのID。 |
| `lifecycle_state`   | 文字列          | `active`または`disabled`のいずれか。 |
| `mode`              | 文字列          | `audit`、`warn`、`enforce`のいずれかを指定します。 |
| `name`              | 文字列          | ポリシーの名前。 |
| `namespace_id`      | 整数         | ポリシーを所有するグループのID。組織エンドポイントを通じて作成されたポリシーの場合、その組織がそのポリシーを所有しているため、または表示できないグループの場合は`null`になります。 |
| `organization_id`   | 整数         | ポリシーが属する組織のID。 |
| `policy_rego`       | 文字列          | ポリシーのルールで、単一のRegoモジュールにコンパイルされます。ルールがないポリシーの場合は`null`。 |
| `policy_scope`      | オブジェクト          | ポリシーの構造化されたスコープ。Regoが直接作成された場合は`null`。 |
| `rules`             | 配列           | ポリシーのルール。 |
| `scope_dimensions`  | 配列           | ポリシーが適用されるかどうかを判断するために`scope_rego`が読み取るドット区切りのコンテキストパス。GitLabはこの値を導出するため、送信する値は無視されます。`scope_rego`が直接作成された場合は`null`、それ以外の場合は配列、ポリシーにスコープが設定されていない場合は空。 |
| `scope_rego`        | 文字列          | Open Policy Agentのポリシー言語である[Rego](https://www.openpolicyagent.org/docs/policy-language)のプログラムとしてのポリシーのスコープ。直接記述されるか、`policy_scope`からコンパイルされます。スコープのないポリシーは、すべてのプロジェクトに適用されるプログラムにコンパイルされるため、常に存在します。 |
| `trigger_type`      | 文字列          | ポリシーが応答するトリガー。 |
| `updated_at`        | 文字列          | ポリシーが最後に変更された日付と時刻。 |
| `version`           | 整数         | ポリシーのリビジョン。少なくとも1つの値を変更する更新は、それを1つ増やします。 |
| `violation_details` | 配列           | ポリシーのルールが制約するコンテキストパスで、`{ path, expected }`エントリとして表されます。`expected`は準拠した値であり、ルールがいずれも指定していない場合は省略されます。GitLabはこの値を`rules`から導出するため、送信した値は無視されます。詳細がまだ導出されていない場合（たとえば、GitLab 19.7より前に保存されたポリシーの場合）は`null`になります。 |

## 組織ポリシー {#organization-policies}

組織エンドポイントを使用して、組織のポリシーを管理します。

前提条件: 

- 組織のオーナーまたはインスタンスの管理者である必要があります。

組織をオプトインするには、`policyStoreExperimentEnabled`を`true`に設定した`organizationUpdate` GraphQLミューテーションを送信します。実験が組織で利用できない場合、ミューテーションはエラーを返します。

ポリシーエンドポイントへのすべての呼び出しは[認証](rest/authentication.md)されている必要があります。組織を管理できない呼び出し元は`403 Forbidden`を受け取り、組織をまったく表示できない呼び出し元は`404 Not Found`を受け取ります。

別の組織に属するポリシーは、存在しないポリシーと区別できません。IDを使用して組織をまたいでポリシーを読み取ったり変更したりすることはできません。

### すべての組織ポリシーを一覧表示する {#list-all-organization-policies}

組織に属するすべてのポリシーを一覧表示します。

```plaintext
GET /organizations/:id/security/policy_store
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ    | 必須 | 説明 |
| ----------------- | ------- | -------- | ----------- |
| `id`              | 整数 | はい      | 組織のID。 |
| `lifecycle_state` | 文字列  | いいえ       | `active`ポリシーのみ、`disabled`ポリシーのみ、またはすべてのポリシー（`all`）を返します。デフォルトは`active`です。 |
| `namespace_ids`   | 配列   | いいえ       | ネームスペースのID。通常はグループとその祖先です。それらのポリシーと組織全体のポリシーのみを返します。一意のIDは最大21個まで指定でき、それを超えると`400 Bad Request`が返されます。GitLab.comでは、デフォルトの組織は組織全体のポリシーを返さず、それがない場合はポリシーを返しません。 |
| `page`            | 整数 | いいえ       | 返す結果のページ。デフォルトは`1`です。 |
| `per_page`        | 整数 | いいえ       | ページあたりの結果数。デフォルトは`20`で、`100`を超える値はすべて`100`に制限されます。 |
| `trigger_type`    | 文字列  | いいえ       | このトリガーに応答するポリシーのみを返します。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。 |

このエンドポイントは[ページ分けされた](rest/_index.md#offset-based-pagination)結果を返します。パフォーマンス上の理由により、組織が持つポリシーの数に関係なく、`x-total`または`x-total-pages`ヘッダー、あるいは`rel="last"` `link`は返されません。次のページがあるかどうかは`x-next-page`を確認してください。

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)の配列を返します。GitLab.comでは、`namespace_ids`を指定しないデフォルトの組織へのリクエストは、`trigger_type`が`project.before_settings_update`、`project.after_create`、`project.after_transfer`、または`ai_agent.before_tool_call`の場合に`400 Bad Request`を返します。これは、これらのトリガーがグループ階層を保持しているためです。

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/organizations/1/security/policy_store?per_page=20"
```

レスポンス例: 

```json
[
  {
    "id": 1,
    "organization_id": 1,
    "namespace_id": null,
    "name": "Block deployments on critical findings",
    "description": null,
    "version": 1,
    "trigger_type": "deployment_requested",
    "rules": [{ "type": "custom", "value": "package governance" }],
    "policy_rego": "package governance\n",
    "actions": [{ "type": "block" }],
    "policy_scope": null,
    "scope_dimensions": [],
    "violation_details": [],
    "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
    "mode": "enforce",
    "lifecycle_state": "active",
    "created_at": "2026-08-07T13:56:32.985Z",
    "updated_at": "2026-08-07T13:56:32.985Z"
  }
]
```

### 組織ポリシーを取得する {#retrieve-an-organization-policy}

組織から単一のポリシーを取得します。

```plaintext
GET /organizations/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性   | タイプ    | 必須 | 説明 |
| ----------- | ------- | -------- | ----------- |
| `id`        | 整数 | はい      | 組織のID。 |
| `policy_id` | 整数 | はい      | ポリシーのID。 |

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。GitLab.comでは、デフォルトの組織はすべてのポリシーに対して`404 Not Found`を返します。各顧客は、自身のグループを通じて自身のポリシーにアクセスします。

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/organizations/1/security/policy_store/1"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": null,
  "name": "Block deployments on critical findings",
  "description": null,
  "version": 1,
  "trigger_type": "deployment_requested",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": null,
  "scope_dimensions": [],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "enforce",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T13:56:32.985Z"
}
```

### 組織ポリシーを作成する {#create-an-organization-policy}

組織内にポリシーを作成します。

```plaintext
POST /organizations/:id/security/policy_store
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ    | 必須 | 説明 |
| ----------------- | ------- | -------- | ----------- |
| `id`              | 整数 | はい      | 組織のID。 |
| `name`            | 文字列  | はい      | ポリシーの名前。最大255文字。組織内で一意である必要があります。 |
| `rules`           | 配列   | はい      | ポリシーのルール。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。少なくとも1つのエントリが必要で、最大5つまで。各エントリは最大4096バイトにシリアル化される必要があります。エントリが65536バイトを超えるRegoモジュールにコンパイルされると拒否されます。そのモジュールは`policy_rego`として返されます。 |
| `trigger_type`    | 文字列  | はい      | ポリシーが応答するトリガー。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。 |
| `actions`         | 配列   | いいえ       | ポリシーが実行するアクション。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。 |
| `description`     | 文字列  | いいえ       | ポリシーの説明。最大4096文字。 |
| `lifecycle_state` | 文字列  | いいえ       | `active`または`disabled`のいずれか。デフォルトは`active`です。 |
| `mode`            | 文字列  | いいえ       | `audit`、`warn`、`enforce`のいずれかを指定します。デフォルトは`warn`です。`ai_agent.before_tool_call`トリガーの場合は`enforce`である必要があります。 |
| `policy_scope`    | オブジェクト  | いいえ       | GitLabが`scope_rego`にコンパイルするポリシーの構造化されたスコープ。その属性については、[ポリシースコープ属性](#policy-scope-attributes)を参照してください。空でない`scope_rego`とは組み合わせられません。Regoの4096文字を超えてコンパイルされると拒否されます。 |
| `scope_rego`      | 文字列  | いいえ       | Regoプログラムとして直接記述されたポリシーのスコープ。GitLabは、記述したとおりにそれを保存します。最大4096文字。空でない値を`policy_scope`と組み合わせることはできません。空の値は、省略した場合と同じ効果があります。Regoとしてパースできない値は`400 Bad Request`を返します。 |

成功すると、[`201 Created`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。次の条件で`400 Bad Request`が返されます:

- 属性が無効です。
- 両方のスコープ形式が指定されています。
- その名前はすでに組織内で使用されています。
- コンパイルされた`scope_rego`が4096文字を超えています。
- `rules`が65536バイトを超えるRegoにコンパイルされます。
- `rules`または`actions`が5つを超えるエントリを保持しています。
- `rules`または`actions`のエントリが4096バイトを超えてシリアル化されます。
- ルールが、`trigger_type`のコンテキストで許可されていないパスまたは値を制約しています。
- ポリシーがアクティブで、組織がすでに`trigger_type`に対して100件のアクティブなポリシーを保持しています。

GitLab.comでは、デフォルトの組織でポリシーを作成すると[`422 Unprocessable Entity`](rest/troubleshooting.md#status-codes)が返されます。独自の組織を持たないグループはデフォルトの組織を共有するため、そこでの組織全体のポリシーはそれらすべてに適用されることになります。代わりにグループ内にポリシーを作成してください。

リクエスト例: 

```shell
curl --request POST --header "PRIVATE-TOKEN: <your_access_token>" \
  --header "Content-Type: application/json" \
  --data '{
    "name": "Block deployments on critical findings",
    "trigger_type": "deployment_requested",
    "rules": [{ "type": "custom", "value": "package governance" }],
    "actions": [{ "type": "block" }],
    "policy_scope": { "compliance_frameworks": [{ "id": 5 }] }
  }' \
  --url "https://gitlab.example.com/api/v4/organizations/1/security/policy_store"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": null,
  "name": "Block deployments on critical findings",
  "description": null,
  "version": 1,
  "trigger_type": "deployment_requested",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": { "compliance_frameworks": [{ "id": 5 }] },
  "scope_dimensions": ["compliance_frameworks"],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "warn",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T13:56:32.985Z"
}
```

### 組織ポリシーを更新する {#update-an-organization-policy}

組織内のポリシーを更新します。パスパラメータ以外のすべての属性はオプションですが、リクエストは少なくとも1つ指定する必要があります。送信されなかった属性はそのまま残り、少なくとも1つの値を変更する更新は`version`を1つ増やします。保存されている値を再指定するリクエストは何も変更せず、`version`はそのまま残ります。

```plaintext
PATCH /organizations/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ    | 必須 | 説明 |
| ----------------- | ------- | -------- | ----------- |
| `id`              | 整数 | はい      | 組織のID。 |
| `policy_id`       | 整数 | はい      | ポリシーのID。 |
| `actions`         | 配列   | いいえ       | ポリシーが実行するアクション。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。保存されているアクションを置き換え、最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。 |
| `description`     | 文字列  | いいえ       | ポリシーの説明。最大4096文字。 |
| `lifecycle_state` | 文字列  | いいえ       | `active`または`disabled`のいずれか。 |
| `mode`            | 文字列  | いいえ       | `audit`、`warn`、`enforce`のいずれかを指定します。 |
| `name`            | 文字列  | いいえ       | ポリシーの名前。最大255文字。組織内で一意である必要があります。 |
| `policy_scope`    | オブジェクト  | いいえ       | GitLabが`scope_rego`にコンパイルするポリシーの構造化されたスコープ。その属性については、[ポリシースコープ属性](#policy-scope-attributes)を参照してください。空でない`scope_rego`とは組み合わせられません。Regoの4096文字を超えてコンパイルされると拒否されます。 |
| `rules`           | 配列   | いいえ       | ポリシーのルール。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。保存されているルールを置き換え、最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。エントリが65536バイトを超えるRegoモジュールにコンパイルされると拒否されます。そのモジュールは`policy_rego`として返されます。 |
| `scope_rego`      | 文字列  | いいえ       | Regoプログラムとして直接記述されたポリシーのスコープ。GitLabは、記述したとおりにそれを保存します。最大4096文字。作成されたプログラムを廃止し、`policy_scope`から再コンパイルするには、空の値を送信します。Regoとしてパースできない値は`400 Bad Request`を返します。 |
| `trigger_type`    | 文字列  | いいえ       | ポリシーが応答するトリガー。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。グループに属するポリシーの場合、`project.before_settings_update`、`project.after_create`、`project.after_transfer`、または`ai_agent.before_tool_call`のいずれかである必要があります。これは、これらのトリガーのみがグループ階層を保持しているためです。 |

ポリシーの名前を変更すると、ポリシー名が生成されたプログラムに表示されるため、GitLabは生成された`scope_rego`を再コンパイルする必要があります。直接作成された`scope_rego`はそのまま残されます。

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。GitLab.comでは、リクエストが有効な場合でも、デフォルトの組織はすべてのポリシーに対して`404 Not Found`を返します。各顧客は、自身のグループを通じて自身のポリシーにアクセスします。以下の条件では`400 Bad Request`が返されます:

- 変更する属性が指定されていません。
- 属性が無効です。
- 両方のスコープ形式が指定されています。
- 新しい名前はすでに組織内で使用されています。
- 再コンパイルされた`scope_rego`が4096文字を超えています。
- 置き換えられる`rules`が65536バイトを超えるRegoにコンパイルされます。
- 置き換えられる`rules`または`actions`が5つを超えるエントリを保持しています。
- 置き換えられる`rules`または`actions`のエントリが4096バイトを超えてシリアル化されます。
- 置き換え後の`rules`、または新しい`trigger_type`の下に保存されたルールが、トリガーのコンテキストで許可されていないパスまたは値を制約しています。
- ポリシーがグループに属しており、新しい`trigger_type`がグループポリシーで使用できるものではありません。
- 組織がすでにそのトリガーに対して100件のアクティブなポリシーを保持している状態で、変更によりポリシーがアクティブ化される、またはアクティブなポリシーが新しい`trigger_type`に移動されます。

リクエスト例: 

```shell
curl --request PATCH --header "PRIVATE-TOKEN: <your_access_token>" \
  --data-urlencode "name=Renamed policy" \
  --url "https://gitlab.example.com/api/v4/organizations/1/security/policy_store/1"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": null,
  "name": "Renamed policy",
  "description": null,
  "version": 2,
  "trigger_type": "deployment_requested",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": null,
  "scope_dimensions": [],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "enforce",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T14:02:47.198Z"
}
```

### 組織ポリシーを削除する {#delete-an-organization-policy}

組織からポリシーを削除します。

```plaintext
DELETE /organizations/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性   | タイプ    | 必須 | 説明 |
| ----------- | ------- | -------- | ----------- |
| `id`        | 整数 | はい      | 組織のID。 |
| `policy_id` | 整数 | はい      | ポリシーのID。 |

成功した場合、[`204 No Content`](rest/troubleshooting.md#status-codes)を返します。GitLab.comでは、デフォルトの組織はすべてのポリシーに対して`404 Not Found`を返します。各顧客は、自身のグループを通じて自身のポリシーにアクセスします。

リクエスト例: 

```shell
curl --request DELETE --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/organizations/1/security/policy_store/1"
```

## グループポリシー {#group-policies}

グループエンドポイントを使用して、グループのポリシーを管理します。これらのエンドポイントでは、`id`はグループのIDまたは[URLエンコードされたパス](rest/_index.md#namespaced-paths)です。

前提条件: 

- グループはポリシーストア実験にオプトインしている必要があります。サブグループは、トップレベルグループのオプトインに従います。
- ポリシーを一覧表示または取得するには、グループのオーナーロールを持っているか、監査担当者であるか、インスタンスの管理者である必要があります。
- ポリシーを作成、更新、または削除するには、グループのオーナーロールを持っているか、インスタンスの管理者である必要があります。

グループは、その`policy_store_experiment_enabled`設定を通じてオプトインします。セキュリティポリシープロジェクトを通じてすでにセキュリティポリシーが設定されているグループは、オプトインできません。

### すべてのグループポリシーを一覧表示する {#list-all-group-policies}

グループに属するすべてのポリシーを一覧表示します。

```plaintext
GET /groups/:id/security/policy_store
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ              | 必須 | 説明 |
| ----------------- | ----------------- | -------- | ----------- |
| `id`              | 整数または文字列 | はい   | IDまたは[URLエンコードされた](rest/_index.md#namespaced-paths)パス。 |
| `lifecycle_state` | 文字列            | いいえ       | `active`ポリシーのみ、`disabled`ポリシーのみ、またはすべてのポリシー（`all`）を返します。デフォルトは`active`です。 |
| `page`            | 整数           | いいえ       | 返す結果のページ。デフォルトは`1`です。 |
| `per_page`        | 整数           | いいえ       | ページあたりの結果数。デフォルトは`20`で、`100`を超える値はすべて`100`に制限されます。 |
| `trigger_type`    | 文字列            | いいえ       | このトリガーに応答するポリシーのみを返します。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。 |

このエンドポイントはページ分割された結果を返します。パフォーマンス上の理由から、グループが保持するポリシーの数にかかわらず、`x-total`ヘッダーや`x-total-pages`ヘッダー、または`rel="last"` `link`を返すことはありません。別のページが続くかどうかを確認するには、`x-next-page`を確認してください。

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)の配列を返します。

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/groups/5/security/policy_store?per_page=20"
```

レスポンス例: 

```json
[
  {
    "id": 1,
    "organization_id": 1,
    "namespace_id": 5,
    "name": "Block settings changes on critical findings",
    "description": null,
    "version": 1,
    "trigger_type": "project.before_settings_update",
    "rules": [{ "type": "custom", "value": "package governance" }],
    "policy_rego": "package governance\n",
    "actions": [{ "type": "block" }],
    "policy_scope": null,
    "scope_dimensions": [],
    "violation_details": [],
    "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
    "mode": "enforce",
    "lifecycle_state": "active",
    "created_at": "2026-08-07T13:56:32.985Z",
    "updated_at": "2026-08-07T13:56:32.985Z"
  }
]
```

### グループポリシーを取得する {#retrieve-a-group-policy}

グループから単一のポリシーを取得します。

```plaintext
GET /groups/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性   | タイプ              | 必須 | 説明 |
| ----------- | ----------------- | -------- | ----------- |
| `id`        | 整数または文字列 | はい      | IDまたは[URLエンコードされた](rest/_index.md#namespaced-paths)パス。 |
| `policy_id` | 整数           | はい      | ポリシーのID。 |

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。

リクエスト例: 

```shell
curl --request GET --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/groups/5/security/policy_store/1"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": 5,
  "name": "Block settings changes on critical findings",
  "description": null,
  "version": 1,
  "trigger_type": "project.before_settings_update",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": null,
  "scope_dimensions": [],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "enforce",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T13:56:32.985Z"
}
```

### グループポリシーを作成する {#create-a-group-policy}

グループ内にポリシーを作成します。

```plaintext
POST /groups/:id/security/policy_store
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ              | 必須 | 説明 |
| ----------------- | ----------------- | -------- | ----------- |
| `id`              | 整数または文字列 | はい      | IDまたは[URLエンコードされた](rest/_index.md#namespaced-paths)パス。 |
| `name`            | 文字列            | はい      | ポリシーの名前。最大255文字。組織内で一意である必要があります。 |
| `rules`           | 配列             | はい      | ポリシーのルール。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。少なくとも1つのエントリが必要で、最大5つまで。各エントリは最大4096バイトにシリアル化される必要があります。エントリが65536バイトを超えるRegoモジュールにコンパイルされると拒否されます。そのモジュールは`policy_rego`として返されます。 |
| `trigger_type`    | 文字列            | はい      | ポリシーが応答するトリガー。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。これらのトリガーのみがグループ階層を保持しているため、`project.before_settings_update`、`project.after_create`、`project.after_transfer`、または`ai_agent.before_tool_call`のいずれかである必要があります。 |
| `actions`         | 配列             | いいえ       | ポリシーが実行するアクション。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。 |
| `description`     | 文字列            | いいえ       | ポリシーの説明。最大4096文字。 |
| `lifecycle_state` | 文字列            | いいえ       | `active`または`disabled`のいずれか。デフォルトは`active`です。 |
| `mode`            | 文字列            | いいえ       | `audit`、`warn`、`enforce`のいずれかを指定します。デフォルトは`warn`です。`ai_agent.before_tool_call`トリガーの場合は`enforce`である必要があります。 |
| `policy_scope`    | オブジェクト            | いいえ       | GitLabが`scope_rego`にコンパイルするポリシーの構造化されたスコープ。その属性については、[ポリシースコープ属性](#policy-scope-attributes)を参照してください。空でない`scope_rego`とは組み合わせられません。Regoの4096文字を超えてコンパイルされると拒否されます。 |
| `scope_rego`      | 文字列            | いいえ       | Regoプログラムとして直接記述されたポリシーのスコープ。GitLabは、記述したとおりにそれを保存します。最大4096文字。空でない値を`policy_scope`と組み合わせることはできません。空の値は、省略した場合と同じ効果があります。Regoとしてパースできない値は`400 Bad Request`を返します。 |

成功すると、[`201 Created`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。以下の条件では`400 Bad Request`が返されます:

- 属性が無効です。
- 両方のスコープ形式が指定されています。
- その名前はすでに組織内で使用されています。
- コンパイルされた`scope_rego`が4096文字を超えています。
- `rules`が65536バイトを超えるRegoにコンパイルされます。
- `rules`または`actions`が5つを超えるエントリを保持しています。
- `rules`または`actions`のエントリが4096バイトを超えてシリアル化されます。
- ルールが、`trigger_type`のコンテキストで許可されていないパスまたは値を制約しています。
- `trigger_type`がグループポリシーで使用できるものではありません。
- ポリシーがアクティブで、`trigger_type`に対して100件のアクティブなポリシーがすでにグループ、その祖先、サブグループ、および組織に属しています。

リクエスト例: 

```shell
curl --request POST --header "PRIVATE-TOKEN: <your_access_token>" \
  --header "Content-Type: application/json" \
  --data '{
    "name": "Block settings changes on critical findings",
    "trigger_type": "project.before_settings_update",
    "rules": [{ "type": "custom", "value": "package governance" }],
    "actions": [{ "type": "block" }],
    "policy_scope": { "compliance_frameworks": [{ "id": 5 }] }
  }' \
  --url "https://gitlab.example.com/api/v4/groups/5/security/policy_store"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": 5,
  "name": "Block settings changes on critical findings",
  "description": null,
  "version": 1,
  "trigger_type": "project.before_settings_update",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": { "compliance_frameworks": [{ "id": 5 }] },
  "scope_dimensions": ["compliance_frameworks"],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "warn",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T13:56:32.985Z"
}
```

### グループポリシーを更新する {#update-a-group-policy}

グループ内のポリシーを更新します。パスパラメータ以外のすべての属性はオプションですが、リクエストは少なくとも1つ指定する必要があります。送信されなかった属性はそのまま残り、少なくとも1つの値を変更する更新は`version`を1つ増やします。保存されている値を再指定するリクエストは何も変更せず、`version`はそのまま残ります。

```plaintext
PATCH /groups/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性         | タイプ              | 必須 | 説明 |
| ----------------- | ----------------- | -------- | ----------- |
| `id`              | 整数または文字列 | はい      | IDまたは[URLエンコードされた](rest/_index.md#namespaced-paths)パス。 |
| `policy_id`       | 整数           | はい      | ポリシーのID。 |
| `actions`         | 配列             | いいえ       | ポリシーが実行するアクション。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。保存されているアクションを置き換え、最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。 |
| `description`     | 文字列            | いいえ       | ポリシーの説明。最大4096文字。 |
| `lifecycle_state` | 文字列            | いいえ       | `active`または`disabled`のいずれか。 |
| `mode`            | 文字列            | いいえ       | `audit`、`warn`、`enforce`のいずれかを指定します。 |
| `name`            | 文字列            | いいえ       | ポリシーの名前。最大255文字。組織内で一意である必要があります。 |
| `policy_scope`    | オブジェクト            | いいえ       | GitLabが`scope_rego`にコンパイルするポリシーの構造化されたスコープ。その属性については、[ポリシースコープ属性](#policy-scope-attributes)を参照してください。空でない`scope_rego`とは組み合わせられません。Regoの4096文字を超えてコンパイルされると拒否されます。 |
| `rules`           | 配列             | いいえ       | ポリシーのルール。エントリ属性については、[ルールおよびアクション属性](#rule-and-action-attributes)を参照してください。保存されているルールを置き換え、最大5つのエントリ。各エントリは最大4096バイトにシリアル化される必要があります。エントリが65536バイトを超えるRegoモジュールにコンパイルされると拒否されます。そのモジュールは`policy_rego`として返されます。 |
| `scope_rego`      | 文字列            | いいえ       | Regoプログラムとして直接記述されたポリシーのスコープ。GitLabは、記述したとおりにそれを保存します。最大4096文字。作成されたプログラムを廃止し、`policy_scope`から再コンパイルするには、空の値を送信します。Regoとしてパースできない値は`400 Bad Request`を返します。 |
| `trigger_type`    | 文字列            | いいえ       | ポリシーが応答するトリガー。[すべてのトリガーを一覧表示](#list-all-triggers)によって返されるIDのいずれか。これらのトリガーのみがグループ階層を保持しているため、`project.before_settings_update`、`project.after_create`、`project.after_transfer`、または`ai_agent.before_tool_call`のいずれかである必要があります。 |

ポリシーの名前を変更すると、ポリシー名が生成されたプログラムに表示されるため、GitLabは生成された`scope_rego`を再コンパイルする必要があります。直接作成された`scope_rego`はそのまま残されます。

成功すると、[`200 OK`](rest/troubleshooting.md#status-codes)と[ポリシー属性](#response-attributes)を返します。以下の条件では`400 Bad Request`が返されます:

- 変更する属性が指定されていません。
- 属性が無効です。
- 両方のスコープ形式が指定されています。
- 新しい名前はすでに組織内で使用されています。
- 再コンパイルされた`scope_rego`が4096文字を超えています。
- 置き換えられる`rules`が65536バイトを超えるRegoにコンパイルされます。
- 置き換えられる`rules`または`actions`が5つを超えるエントリを保持しています。
- 置き換えられる`rules`または`actions`のエントリが4096バイトを超えてシリアル化されます。
- 置き換え後の`rules`、または新しい`trigger_type`の下に保存されたルールが、トリガーのコンテキストで許可されていないパスまたは値を制約しています。
- 新しい`trigger_type`がグループポリシーで使用できるものではありません。
- グループ、その祖先、サブグループ、および組織に、そのトリガーに対する100件のアクティブなポリシーがすでに属している状態で、変更によりポリシーがアクティブ化される、またはアクティブなポリシーが新しい`trigger_type`に移動されます。

リクエスト例: 

```shell
curl --request PATCH --header "PRIVATE-TOKEN: <your_access_token>" \
  --data-urlencode "name=Renamed policy" \
  --url "https://gitlab.example.com/api/v4/groups/5/security/policy_store/1"
```

レスポンス例: 

```json
{
  "id": 1,
  "organization_id": 1,
  "namespace_id": 5,
  "name": "Renamed policy",
  "description": null,
  "version": 2,
  "trigger_type": "project.before_settings_update",
  "rules": [{ "type": "custom", "value": "package governance" }],
  "policy_rego": "package governance\n",
  "actions": [{ "type": "block" }],
  "policy_scope": null,
  "scope_dimensions": [],
  "violation_details": [],
  "scope_rego": "package gitlab.scope\n\napplicable := [result.policy | some result in results; result.applies]\n...",
  "mode": "enforce",
  "lifecycle_state": "active",
  "created_at": "2026-08-07T13:56:32.985Z",
  "updated_at": "2026-08-07T14:02:47.198Z"
}
```

### グループポリシーを削除する {#delete-a-group-policy}

グループからポリシーを削除します。

```plaintext
DELETE /groups/:id/security/policy_store/:policy_id
```

サポートされている属性は以下のとおりです: 

| 属性   | タイプ              | 必須 | 説明 |
| ----------- | ----------------- | -------- | ----------- |
| `id`        | 整数または文字列 | はい      | IDまたは[URLエンコードされた](rest/_index.md#namespaced-paths)パス。 |
| `policy_id` | 整数           | はい      | ポリシーのID。 |

成功した場合、[`204 No Content`](rest/troubleshooting.md#status-codes)を返します。

リクエスト例: 

```shell
curl --request DELETE --header "PRIVATE-TOKEN: <your_access_token>" \
  --url "https://gitlab.example.com/api/v4/groups/5/security/policy_store/1"
```
