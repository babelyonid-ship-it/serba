---
stage: Plan
group: Work Items
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: GitLabクイックアクション
description: コマンド、ショートカット、インラインアクション。
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

クイックアクションは、GitLabの一般的なアクションに対するテキストベースのショートカットを提供します。クイックアクションは、以下を行います:

- ユーザーインターフェースを使用せずに、一般的なアクションを実行する。
- イシュー、マージリクエスト、エピック、コミットの操作をサポートする。
- 説明またはコメントを保存する時に、自動的に実行する。
- 特定のコンテキストと条件に対応する。
- 別々の行に入力された複数のコマンドを処理する。

たとえば、クイックアクションを使用すると次のことができます:

- ユーザーを割り当てる。
- ラベルを追加する。
- 期限を設定する。
- 状態を変更する。
- その他の属性を設定する。

各コマンドはスラッシュ（`/`）で始まり、別の行に入力する必要があります。多くのクイックアクションはパラメータを受け入れます。パラメータは、引用符（`"`）または特定の形式で入力できます。

## パラメータ {#parameters}

多くのクイックアクションでは、パラメータが必要です。たとえば、`/assign`クイックアクションには、ユーザー名が必要です。GitLabでは、クイックアクションと組み合わせて[オートコンプリート文字](autocomplete_characters.md)を使用し、利用可能な値の一覧を表示することで、ユーザーがパラメータを入力しやすくしています。

パラメータを手動で入力する場合は、次の文字のみが含まれている場合を除き、二重引用符（`"`）で囲む必要があります:

- ASCII文字
- 数字（0-9）
- アンダースコア（`_`）、ハイフン（`-`）、疑問符（`?`）、ドット（`.`）、アンパサンド（`&`）、アットマーク（`@`）

パラメータは大文字と小文字が区別されます。オートコンプリートはこれを処理し、引用符の挿入を自動的に行います。

## クイックアクション {#quick-actions}

{{< history >}}

- GitLab 18.1で、エピックが作業アイテムとして[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/468310)されました。
- `/cc`クイックアクションはGitLab 18.3で[削除](https://gitlab.com/gitlab-org/gitlab/-/issues/369571)されました。

{{< /history >}}

次のクイックアクションは、説明、ディスカッション、スレッドに適用できます。一部のクイックアクションは、すべてのサブスクリプションプランで利用できるとは限りません。

### `add_child` {#add_child}

1つまたは複数のアイテムを子アイテムとして追加します。

対応:

- エピック（イシュー、タスク、目標、または主な成果を追加）
- イシュー（タスク、目標、または主な成果を追加）
- 目標（目標または主な成果を追加）

パラメータは以下のとおりです:

- `<item>`: 子として追加するアイテム。値は、`#item`、`group/project#item`、またはアイテムのURLの形式である必要があります。複数の作業アイテムを子アイテムとして同時に追加できます。

例: 

- 単一の子アイテムを追加します:

  ```plaintext
  /add_child #123
  ```

- 複数の子アイテムを追加します:

  ```plaintext
  /add_child #123 #456 group/project#789
  ```

- URLを使用して子アイテムを追加します:

  ```plaintext
  /add_child https://gitlab.com/group/project/-/work_items/123
  ```

### `add_contacts` {#add_contacts}

1つまたは複数のアクティブなCRMの連絡先を追加します。

対応:

- イシュー

パラメータは以下のとおりです:

- `[contact:email1@example.com]`: `contact:email@example.com`形式の1つまたは複数の連絡先メール。

例: 

- 単一の連絡先を追加します:

  ```plaintext
  /add_contacts [contact:alex@example.com]
  ```

- 複数の連絡先を追加します:

  ```plaintext
  /add_contacts [contact:alex@example.com] [contact:sam@example.com]
  ```

追加の詳細:

- 詳細については、[CRMの連絡先](../crm/_index.md)を参照してください。

### `add_email` {#add_email}

{{< history >}}

- GitLab 18.10で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/350460)になりました。機能フラグ`issue_email_participants`は削除されました。
- タスクでは、GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/266746)されました。

{{< /history >}}

最大6人のメール参加者を追加します。

対応:

- インシデント
- イシュー
- タスク
- チケット

パラメータは以下のとおりです:

- `email1 email2`: スペースで区切られた1つまたは複数のメールアドレス。

例: 

- 単一のメール参加者を追加します:

  ```plaintext
  /add_email alex@example.com
  ```

- 複数のメール参加者を追加します:

  ```plaintext
  /add_email alex@example.com sam@example.com
  ```

追加の詳細:

- [イシューテンプレート](description_templates.md)ではサポートされていません。
- 詳細については、[メール参加者](service_desk/external_participants.md)を参照してください。

### `approve` {#approve}

マージリクエストを承認します。

対応:

- マージリクエスト

例: 

- マージリクエストを承認します:

  ```plaintext
  /approve
  ```

追加の詳細:

- マージリクエストの承認を取り消すには、[`/unapprove`](#unapprove)を使用します。

### `assign` {#assign}

{{< history >}}

- GitLab 18.2でエピック向けに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/551805)されました。

{{< /history >}}

1人以上のユーザーを作業アイテムに割り当てます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `@user1 @user2`: 割り当てる1人または複数のユーザー名。ユーザー名には`@`というプレフィックスを付ける必要があります。
- `me`: 作業アイテムに自分自身を割り当てます。

例: 

- 単一のユーザーを割り当て:

  ```plaintext
  /assign @alex
  ```

- 複数のユーザーを割り当て:

  ```plaintext
  /assign @alex @sam
  ```

- 自分自身を割り当てます:

  ```plaintext
  /assign me
  ```

追加の詳細:

- GitLab PremiumおよびUltimateでは、ユーザー名をスペースで区切って指定することで、複数のユーザーを1つのコマンドで割り当てられます。GitLab Freeでは、指定したユーザーのうち1人のみが割り当てられます。詳細については、[複数の担当者](issues/multiple_assignees_for_issues.md)を参照してください。
- 担当者を削除するには、[`/unassign`](#unassign)を使用します。
- 担当者を置き換えるには、[`/reassign`](#reassign)を使用します。

### `assign_reviewer` {#assign_reviewer}

1人以上のユーザーをレビュアーとして割り当てるか、既存のレビュアーに新しいレビューをリクエストします。

[`/request_review`](#request_review)のエイリアスです。

対応:

- マージリクエスト

パラメータは以下のとおりです:

- `@user1 @user2`: レビュアーとして割り当てる1人または複数のユーザー名。ユーザー名には`@`というプレフィックスを付ける必要があります。
- `me`: 自分自身をレビュアーとして割り当てます。

例: 

- 単一のレビュアーを割り当てます:

  ```plaintext
  /assign_reviewer @alex
  ```

- 複数のレビュアーを割り当てます:

  ```plaintext
  /assign_reviewer @alex @sam
  ```

- 自分自身をレビュアーとして割り当てます:

  ```plaintext
  /assign_reviewer me
  ```

追加の詳細:

- ユーザーがまだレビュアーでない場合は、そのユーザーをレビュアーとして割り当てます。
- ユーザーがすでにレビュアーである場合は、そのユーザーに新しいレビューをリクエストします（レビューの状態がリセットされ、通知が送信されます）。
- スペースでユーザー名を区切ると、1つのコマンドで複数のユーザーを割り当てることができます。
- `/reviewer`も、このコマンドのエイリアスです。
- レビュアーを置き換えるには、[`/reassign_reviewer`](#reassign_reviewer)を使用します。
- レビュアーを削除するには、[`/unassign_reviewer`](#unassign_reviewer)を使用します。
- 詳細については、[`/request_review`](#request_review)を参照してください。

### `award` {#award}

絵文字リアクションを切り替えます。

対応:

- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `:emoji:`: 切り替える絵文字リアクション。`:emoji_name:`形式にする必要があります。

例: 

- 賛成リアクションを切り替えます:

  ```plaintext
  /award :thumbsup:
  ```

- ハートリアクションを切り替えます:

  ```plaintext
  /award :heart:
  ```

追加の詳細:

- `/award`は`/react`のエイリアスです。
- 詳細については、[絵文字リアクション](../emoji_reactions.md)を参照してください。

### `blocked_by` {#blocked_by}

アイテムを他のアイテムによってブロックされているとしてマークします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `<item1> <item2>`: このアイテムをブロックする1つまたは複数のアイテム。値は、`#item`、`group/project#item`、または完全なURLの形式にする必要があります。マージリクエストの場合は、`!merge_request`、`group/project!merge_request`、またはマージリクエストのURLを使用します。

例: 

- 単一のアイテムでブロックされたものとしてマークします:

  ```plaintext
  /blocked_by #123
  ```

- 複数のアイテムでブロックされたものとしてマークします:

  ```plaintext
  /blocked_by #123 group/project#456
  ```

- URLを使用してアイテムでブロックされたものとしてマークします:

  ```plaintext
  /blocked_by https://gitlab.com/group/project/-/work_items/123
  ```

- マージリクエストを別のマージリクエストによってブロックされているものとしてマークします:

  ```plaintext
  /blocked_by !456
  ```

追加の詳細:

- ブロック関係を削除するには、[`/unlink`](#unlink)を使用します。
- ブロック関係にせずに関連としてマークするには、[`/relate`](#relate)を使用します。

### `blocks` {#blocks}

アイテムを他のアイテムをブロックしているとしてマークします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `<item1> <item2>`: このアイテムがブロックする1つまたは複数のアイテム。値は、`#item`、`group/project#item`、または完全なURLの形式にする必要があります。マージリクエストの場合は、`!merge_request`、`group/project!merge_request`、またはマージリクエストのURLを使用します。

例: 

- 単一のアイテムをブロックするものとしてマークします:

  ```plaintext
  /blocks #123
  ```

- 複数のアイテムをブロックするものとしてマークします:

  ```plaintext
  /blocks #123 group/project#456
  ```

- URLを使用してアイテムをブロックするものとしてマークします:

  ```plaintext
  /blocks https://gitlab.com/group/project/-/work_items/123
  ```

- マージリクエストを別のマージリクエストをブロックしているものとしてマークします:

  ```plaintext
  /blocks !456
  ```

追加の詳細:

- ブロック関係を削除するには、[`/unlink`](#unlink)を使用します。
- ブロック関係にせずに関連としてマークするには、[`/relate`](#relate)を使用します。

### `board_move` {#board_move}

イシューをボードの列に移動します。

対応:

- イシュー

パラメータは以下のとおりです:

- `~column`: イシューを移動するボード列のラベル名。`~`というプレフィックスを付ける必要があります。

例: 

- 列に移動します:

  ```plaintext
  /board_move ~"In Progress"
  ```

追加の詳細:

- プロジェクトには、イシューボードが1つだけ必要です。

### `checkin_reminder` {#checkin_reminder}

{{< history >}}

- GitLab 16.4で`okrs_mvc`および`okr_checkin_reminders`フラグとともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/422761) されました。デフォルトでは無効になっています。

{{< /history >}}

目標のチェックインリマインダーをスケジュールします。

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

対応:

- 目標

パラメータは以下のとおりです:

- `<cadence>`: リマインダーのケイデンス。オプションは次のとおりです:
  - `weekly`
  - `twice-monthly`
  - `monthly`
  - `never`（デフォルト）

例: 

- 毎週のリマインダーを設定します:

  ```plaintext
  /checkin_reminder weekly
  ```

- リマインダーをオフにする:

  ```plaintext
  /checkin_reminder never
  ```

追加の詳細:

- 詳細については、[OKRチェックインリマインダーのスケジュール](../okrs.md#schedule-okr-check-in-reminders)を参照してください。

### `clear_health_status` {#clear_health_status}

ヘルスステータスをクリアします。

対応:

- エピック
- イシュー
- タスク
- 目標
- 主な成果

例: 

- ヘルスステータスをクリアします:

  ```plaintext
  /clear_health_status
  ```

追加の詳細:

- 詳細については、[ヘルスステータス](issues/managing_issues.md#health-status)を参照してください。

### `clear_weight` {#clear_weight}

ウェイトをクリアします。

対応:

- イシュー
- タスク

例: 

- ウェイトをクリアします:

  ```plaintext
  /clear_weight
  ```

### `clone` {#clone}

指定されたグループまたはプロジェクトに作業アイテムをクローンします。

対応:

- エピック
- インシデント
- イシュー

パラメータは以下のとおりです:

- `<path/to/group_or_project>`: ターゲットグループまたはプロジェクトへのパス。指定されていない場合、現在のプロジェクトにクローンされます。
- `--with_notes`: クローンにコメントとシステムノートを含めるオプションのフラグ。
- `[type:<work item type>]`（オプション）: 対象のネームスペースで使用する作業アイテムタイプです。省略すると、元の作業アイテムタイプが保持されます。複数の単語で構成されるタイプ名（例: `Key Result`）は、`]`が値の終端となるため、引用符で囲む必要はありません。

例: 

- 別のプロジェクトにクローンします:

  ```plaintext
  /clone group/project
  ```

- 現在のプロジェクトにクローンします:

  ```plaintext
  /clone
  ```

- 注記を付けてクローン:

  ```plaintext
  /clone group/project --with_notes
  ```

- 別のプロジェクトにクローンし、特定の作業アイテムタイプに変換する:

  ```plaintext
  /clone group/project [type:Issue]
  ```

- 複数の単語で構成されるタイプ名を使用してクローンする:

  ```plaintext
  /clone group/project [type:Key Result]
  ```

追加の詳細:

- ターゲットにラベル、マイルストーン、エピックなどの同等のオブジェクトが含まれている限り、可能な限り多くのデータをコピーします。
- `--with_notes`が引数として指定されていない限り、コメントまたはシステムノートはコピーしません。`--with_notes`を指定すると、クローンによって内部メモを含むすべてのコメントがコピーされます。
- タイプが指定されていない場合、元の作業アイテムタイプが保持されます。そのタイプが対象のネームスペースで使用できない場合、クローンは失敗します。
- タイプが指定されている場合、作業アイテムはそのタイプに変換されます。そのタイプが対象のネームスペースで使用できない場合、クローンは失敗します。
- `[type:...]`の値は、対象のネームスペースで使用可能な作業アイテムタイプの名前と大文字小文字を区別せずに照合されます。
- 解決されたタイプが対象のネームスペースでオフになっている場合（アーカイブされている、管理者によってオフにされている、または対象のコンテキストで表示されない場合）、クローンは失敗します。
- 同じネームスペースにクローンする場合、`[type:...]`の引数は検証されますが、変換は行われません。クローンは元の作業アイテムタイプを保持します。
- 組み込みタイプ間（たとえば、`Issue`、`Task`、`Incident`）の基本的なタイプ変換は、すべてのプランで利用できます。
- カスタム作業アイテムタイプとネームスペースごとのタイプの可視性は、GitLab.comではPremiumおよびUltimateプランの機能です。ご利用のサブスクリプションで対象のネームスペースにそのタイプが使用できない場合、クローンは失敗し、エラーメッセージに使用可能なタイプが表示されます。

### `close` {#close}

作業アイテムを閉じます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- 作業アイテムを閉じます:

  ```plaintext
  /close
  ```

追加の詳細:

- 作業アイテムを再度開くには、[`/reopen`](#reopen)を使用します。

### `confidential` {#confidential}

作業アイテムを機密としてマークします。

対応:

- エピック
- インシデント
- イシュー
- タスク
- 目標
- 主な成果

例: 

- 機密としてマークします:

  ```plaintext
  /confidential
  ```

追加の詳細:

- 詳細については、[機密イシューを表示できるユーザー](issues/confidential_issues.md#who-can-see-confidential-issues) 、[OKR](../okrs.md#who-can-see-confidential-okrs) 、または[タスク](../tasks.md#who-can-see-confidential-tasks)を参照してください。
- アイテムを非公開ではなく公開にするには、右上にある**その他の操作**（{{< icon name="ellipsis_v" >}}）を選択し、**公開に設定する**を選択します。

### `convert_to_ticket` {#convert_to_ticket}

イシューをサービスデスクチケットに変換します。

対応:

- インシデント
- イシュー

パラメータは以下のとおりです:

- `<email address>`: チケットに関連付けるメールアドレス。

例: 

- チケットに変換します:

  ```plaintext
  /convert_to_ticket user@example.com
  ```

追加の詳細:

- このクイックアクションは、プロジェクトに対して[サービスデスクが設定されている](service_desk/configure.md)場合にのみ使用できます。GitLab Self-Managedでは、インスタンスでメールのサブアドレッシングまたはキャッチオールメールボックスを使用して[受信メール](../../administration/incoming_email.md)を設定しておく必要もあります。
- 詳細については、[サービスデスクチケットへの通常のイシューの変換](service_desk/using_service_desk.md#convert-a-regular-issue-to-a-service-desk-ticket)を参照してください。

### `copy_metadata` {#copy_metadata}

{{< history >}}

- GitLab 17.9で、タスク、目標、主な成果向けに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/509076)されました。

{{< /history >}}

別のアイテムからラベルとマイルストーンをコピーします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `<#item>`: メタデータのコピー元のアイテム。マージリクエストの場合は、`!MR_IID`形式を使用します。その他のアイテムの場合は、`#item`またはURLを使用します。

例: 

- イシューからメタデータをコピーします:

  ```plaintext
  /copy_metadata #123
  ```

- マージリクエストからメタデータをコピーします:

  ```plaintext
  /copy_metadata !456
  ```

- URLを使用して作業アイテムからメタデータをコピーします:

  ```plaintext
  /copy_metadata https://gitlab.com/group/project/-/work_items/123
  ```

追加の詳細:

- メタデータのコピー元のアイテムは、同じネームスペース内にある必要があります。

### `create_merge_request` {#create_merge_request}

現在のイシューから開始して、新しいマージリクエストを作成します。

対応:

- インシデント
- イシュー
- タスク

パラメータは以下のとおりです:

- `<branch name>`: マージリクエスト用に作成するブランチの名前。

例: 

- マージリクエストを作成します:

  ```plaintext
  /create_merge_request fix-bug-123
  ```

### `done` {#done}

To Doアイテムを完了としてマークします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- To Doを完了としてマークします:

  ```plaintext
  /done
  ```

### `draft` {#draft}

マージリクエストのドラフトステータスを設定します。

対応:

- マージリクエスト

例: 

- 下書きとしてマークします:

  ```plaintext
  /draft
  ```

追加の詳細:

- 詳細については、[下書きの状態](merge_requests/drafts.md)を参照してください。

### `due` {#due}

期限を設定します。

対応:

- エピック
- インシデント
- イシュー
- タスク
- 主な成果

パラメータは以下のとおりです:

- `<date>`: 期限。有効な日付の例としては、`in 2 days`、`this Friday`、`December 31st`などがあります。

例: 

- 特定の日付に期限を設定します:

  ```plaintext
  /due December 31st
  ```

- 今日を基準に期限を相対的に設定します:

  ```plaintext
  /due in 2 days
  ```

- 次の金曜日に期限を設定します:

  ```plaintext
  /due this Friday
  ```

追加の詳細:

- 日付形式の例については、[Chronicの例](https://gitlab.com/gitlab-org/ruby/gems/gitlab-chronic#examples)を参照してください。
- 期限を削除するには、[`/remove_due_date`](#remove_due_date)を使用します。

### `duplicate` {#duplicate}

このアイテムを閉じて、別のアイテムに関連するものとしてマークします。

対応:

- エピック
- インシデント
- イシュー

パラメータは以下のとおりです:

- `<item>`: これが重複しているアイテム。値は、`#item`、`group/project#item`、またはURLの形式にする必要があります。

例: 

- 重複としてマークします:

  ```plaintext
  /duplicate #123
  ```

- URLを使用して重複としてマークします:

  ```plaintext
  /duplicate https://gitlab.com/group/project/-/work_items/123
  ```

### `epic` {#epic}

子アイテムとしてエピックに追加します。

対応:

- エピック
- イシュー

パラメータは以下のとおりです:

- `<epic>`: このアイテムを追加するエピック。値は、`&epic`、`#epic`、`group&epic`、`group#epic`、またはエピックへのURLの形式にする必要があります。

例: 

- 参照によりエピックに追加します:

  ```plaintext
  /epic &123
  ```

- グループと参照によりエピックに追加します:

  ```plaintext
  /epic group&456
  ```

- URLを使用してエピックに追加します:

  ```plaintext
  /epic https://gitlab.com/groups/group/-/epics/123
  ```

追加の詳細:

- `/set_parent`の動作は同じですが、より多くの作業アイテムタイプで使用できます。

### `estimate` {#estimate}

時間見積もりを設定します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `<time>`: 時間見積もり。例: `1mo 2w 3d 4h 5m`。

例: 

- 時間見積もりを設定します:

  ```plaintext
  /estimate 1mo 2w 3d 4h 5m
  ```

- 時間見積もりを時間単位で設定します:

  ```plaintext
  /estimate 8h
  ```

追加の詳細:

- `/estimate_time`は`/estimate`のエイリアスです。
- 見積もりを削除するには、[`/remove_estimate`](#remove_estimate)を使用します。
- 詳細については、[タイムトラッキング](time_tracking.md)を参照してください。

### `health_status` {#health_status}

ヘルスステータスを設定します。

対応:

- エピック
- イシュー
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `<value>`: ヘルスステータス値。有効なオプションは、`on_track`、`needs_attention`、および`at_risk`です。

例: 

- ヘルスステータスを順調に設定します:

  ```plaintext
  /health_status on_track
  ```

- ヘルスステータスを要対応に設定します:

  ```plaintext
  /health_status needs_attention
  ```

- ヘルスステータスを危険に設定します:

  ```plaintext
  /health_status at_risk
  ```

追加の詳細:

- 詳細については、[ヘルスステータス](issues/managing_issues.md#health-status)を参照してください。

### `internal_note` {#internal_note}

{{< history >}}

- GitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/553068)されました。

{{< /history >}}

コメントを内部メモにします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- チケット
- 目標
- 主な成果

例: 

- コメントを内部メモにする:

  ```plaintext
  This is an internal comment.
  /internal_note
  ```

追加の詳細:

- プランナー、レポーター、デベロッパー、メンテナー、またはオーナーのロールが必要です。
- `/internal_note`は、説明文、非内部ディスカッションでの返信、または既存のコメントを編集する際には使用できません。
- 内部メモを通常のコメントに変換することはできません。
- 詳細については、[内部メモ](../discussions/_index.md#add-an-internal-note)を参照してください。

### `iteration` {#iteration}

イテレーションを設定します。

対応:

- インシデント
- イシュー

パラメータは以下のとおりです:

- `*iteration:<iteration ID> or <iteration name>`: IDまたは名前で特定のイテレーションに設定します。
- `[cadence:<iteration cadence ID> or <iteration cadence name>] <--current or --next>`: 特定のケイデンスの現在または次のイテレーションに設定します。
- `--current`または`--next`: グループに1つのイテレーションケイデンスがある場合、現在または次のイテレーションに設定します。

例: 

- 名前で特定のイテレーションに設定します:

  ```plaintext
  /iteration *iteration:"Late in July"
  ```

- ケイデンスの現在のイテレーションに設定します:

  ```plaintext
  /iteration [cadence:"Team cadence"] --current
  ```

- グループに1つのケイデンスがある場合、次のイテレーションに設定します:

  ```plaintext
  /iteration --next
  ```

追加の詳細:

- イテレーションを削除するには、[`/remove_iteration`](#remove_iteration)を使用します。

### `label` {#label}

1つまたは複数のラベルを追加します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `~label1 ~label2`: 1つまたは複数のラベル名。ラベル名はチルダ（`~`）なしで開始することもできますが、混合構文はサポートされていません。

例: 

- 単一のラベルを追加します:

  ```plaintext
  /label ~bug
  ```

- 複数のラベルを追加します:

  ```plaintext
  /label ~bug ~"high priority"
  ```

- チルダなしでラベルを追加します:

  ```plaintext
  /label bug "high priority"
  ```

追加の詳細:

- 名前にスペースが含まれるラベルは、二重引用符で囲む必要があります。
- `/labels`は`/label`のエイリアスです。
- ラベルを削除するには、[`/unlabel`](#unlabel)を使用します。
- ラベルを置き換えるには、[`/relabel`](#relabel)を使用します。

### `link` {#link}

インシデント内のリンクされたリソースにリンクと説明を追加します。

対応:

- インシデント

例: 

- リンクされたリソースを追加します:

  ```plaintext
  /link
  ```

追加の詳細:

- 詳細については、[リンクされたリソース](../../operations/incident_management/linked_resources.md)を参照してください。

### `lock` {#lock}

ディスカッションをロックします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

例: 

- ディスカッションをロックします:

  ```plaintext
  /lock
  ```

追加の詳細:

- ディスカッションのロックを解除するには、[`/unlock`](#unlock)を使用します。

### `merge` {#merge}

変更をマージする。

対応:

- マージリクエスト

例: 

- マージリクエストをマージします:

  ```plaintext
  /merge
  ```

追加の詳細:

- プロジェクトの設定によっては、[パイプラインが成功したとき](merge_requests/auto_merge.md)、または[マージトレイン](../../ci/pipelines/merge_trains.md)への追加が行われる場合があります。

### `milestone` {#milestone}

{{< history >}}

- GitLab 18.2でエピック向けに[導入](https://gitlab.com/groups/gitlab-org/-/work_items/329)されました。

{{< /history >}}

マイルストーンを設定します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `%milestone`: マイルストーン名。`%`というプレフィックスを付ける必要があります。

例: 

- マイルストーンを設定します:

  ```plaintext
  /milestone %"Sprint 1"
  ```

追加の詳細:

- マイルストーンを削除するには、[`/remove_milestone`](#remove_milestone)を使用します。

### `move` {#move}

作業アイテムを別のグループまたはプロジェクトに移動します。

対応:

- エピック
- インシデント
- イシュー

パラメータは以下のとおりです:

- `<path/to/group_or_project>`: ターゲットグループまたはプロジェクトへのパス。
- `[type:<work item type>]`（オプション）: 対象のネームスペースで使用する作業アイテムタイプです。省略すると、元の作業アイテムタイプが保持されます。複数の単語で構成されるタイプ名（例: `Key Result`）は、`]`が値の終端となるため、引用符で囲む必要はありません。

例: 

- 別のプロジェクトに移動します:

  ```plaintext
  /move group/project
  ```

- 別のプロジェクトに移動し、特定の作業アイテムタイプに変換する:

  ```plaintext
  /move group/project [type:Issue]
  ```

- 複数の単語で構成されるタイプ名を使用して移動する:

  ```plaintext
  /move group/project [type:Key Result]
  ```

追加の詳細:

- この移動では、内部メモを含む作業アイテムのすべてのコメントが移動先にコピーされます。アクセス権限が異なる場所に作業アイテムを移動する前に、内部メモを含め、機密データが含まれていないことを確認してください。
- タイプが指定されていない場合、元の作業アイテムタイプが保持されます。そのタイプが対象のネームスペースで使用できない場合、移動は失敗します。
- タイプが指定されている場合、作業アイテムはそのタイプに変換されます。そのタイプが対象のネームスペースで使用できない場合、移動は失敗します。
- `[type:...]`の値は、対象のネームスペースで使用可能な作業アイテムタイプの名前と大文字小文字を区別せずに照合されます。
- 解決されたタイプが対象のネームスペースでオフになっている場合（アーカイブされている、管理者によってオフにされている、または対象のコンテキストで表示されない場合）、移動は失敗します。
- 同じネームスペースに移動する場合、`[type:...]`の引数は検証されますが、変換は行われません。作業アイテムは既存のタイプを保持します。
- 組み込みタイプ間（たとえば、`Issue`、`Task`、`Incident`）の基本的なタイプ変換は、すべてのプランで利用できます。
- カスタム作業アイテムタイプとネームスペースごとのタイプの可視性は、GitLab.comではPremiumおよびUltimateプランの機能です。ご利用のサブスクリプションで対象のネームスペースにそのタイプが使用できない場合、移動は失敗し、エラーメッセージに使用可能なタイプが表示されます。

### `page` {#page}

インシデントのエスカレーションを開始します。

対応:

- インシデント

パラメータは以下のとおりです:

- `<policy name>`: エスカレーションポリシー名。

例: 

- エスカレーションポリシーを開始します:

  ```plaintext
  /page "On-call policy"
  ```

### `promote_to` {#promote_to}

作業アイテムを特定のタイプにプロモートします。

対応:

- イシュー
- タスク
- 主な成果

パラメータは以下のとおりです:

- `<type>`: プロモート先のタイプ。利用可能なオプションは以下のとおりです:
  - `Epic`（イシューの場合）
  - `Incident`（イシューの場合）
  - `issue`（タスクの場合）
  - `objective`（主な成果の場合）

例: 

- イシューをエピックにプロモートします:

  ```plaintext
  /promote_to Epic
  ```

- タスクをイシューにプロモートします:

  ```plaintext
  /promote_to issue
  ```

- 主な成果を目標にプロモートします:

  ```plaintext
  /promote_to objective
  ```

追加の詳細:

- イシューの場合、`/promote_to_incident`は`/promote_to Incident`のショートカットです。
- 作業アイテムのタイプを変更するには、[`/type`](#type)も使用します。

### `promote_to_incident` {#promote_to_incident}

イシューをインシデントにプロモートします。

対応:

- イシュー

例: 

- インシデントにプロモートします:

  ```plaintext
  /promote_to_incident
  ```

追加の詳細:

- このクイックアクションは、新しいイシューの作成時にも使用できます。

### `publish` {#publish}

イシューを関連付けられたステータスページに公開します。

対応:

- イシュー

例: 

- ステータスページに公開します:

  ```plaintext
  /publish
  ```

追加の詳細:

- 詳細については、[ステータスページ](../../operations/incident_management/status_page.md)を参照してください。

### `react` {#react}

絵文字リアクションを切り替えます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `:emoji:`: 切り替える絵文字リアクション。`:emoji_name:`形式にする必要があります。

例: 

- 賛成リアクションを切り替えます:

  ```plaintext
  /react :thumbsup:
  ```

- ハートリアクションを切り替えます:

  ```plaintext
  /react :heart:
  ```

追加の詳細:

- `/award`は`/react`のエイリアスです。

### `ready` {#ready}

マージリクエストの準備完了ステータスを設定します。

対応:

- マージリクエスト

例: 

- 準備完了としてマークします:

  ```plaintext
  /ready
  ```

追加の詳細:

- 詳しくは、[マージリクエストを準備完了としてマークする](merge_requests/drafts.md#mark-merge-requests-as-ready)を参照してください。

### `reassign` {#reassign}

{{< history >}}

- GitLab 18.2でエピック向けに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/551805)されました。

{{< /history >}}

現在の担当者を、指定された担当者と置き換えます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `@user1 @user2`: 割り当てる1人または複数のユーザー名。ユーザー名には`@`というプレフィックスを付ける必要があります。

例: 

- 単一ユーザー名に再割り当てします:

  ```plaintext
  /reassign @alex
  ```

- 複数ユーザー名に再割り当てします:

  ```plaintext
  /reassign @alex @sam
  ```

追加の詳細:

- 以前の割り当て担当者を置き換えずに割り当て担当者を追加するには、[`/assign`](#assign)を使用します。
- 担当者を削除するには、[`/unassign`](#unassign)を使用します。
- 担当者を置き換えるには、[`/reassign`](#reassign)を使用します。

### `reassign_reviewer` {#reassign_reviewer}

現在のレビュアーを、指定されたレビュー担当者と置き換えます。

対応:

- マージリクエスト

パラメータは以下のとおりです:

- `@user1 @user2`: レビュアーとして割り当てる1人または複数のユーザー名。ユーザー名には`@`というプレフィックスを付ける必要があります。

例: 

- 単一のレビュアーに再割り当てします:

  ```plaintext
  /reassign_reviewer @alex
  ```

- 複数のレビュアーに再割り当てします:

  ```plaintext
  /reassign_reviewer @alex @sam
  ```

追加の詳細:

- 以前のレビュアーを置き換えずにレビュアーを割り当てるには、[`/assign_reviewer`](#assign_reviewer)を使用します。
- レビュアーを削除するには、[`/unassign_reviewer`](#unassign_reviewer)を使用します。

### `rebase` {#rebase}

ソースブランチをターゲットブランチの最新のコミットにリベースします。競合がある場合、何も起こりません。

対応:

- マージリクエスト

例: 

- マージリクエストをリベースします:

  ```plaintext
  /rebase
  ```

追加の詳細:

- 詳細については、[Gitのトラブルシューティング](../../topics/git/troubleshooting_git.md)を参照してください。

### `relabel` {#relabel}

現在のラベルを、指定されたラベルと置き換えます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `~label1 ~label2`: 1つまたは複数のラベル名。ラベル名はチルダ（`~`）なしで開始することもできますが、混合構文はサポートされていません。

例: 

- 単一のラベルと置換します:

  ```plaintext
  /relabel ~bug
  ```

- 複数のラベルと置換します:

  ```plaintext
  /relabel ~bug ~"high priority"
  ```

追加の詳細:

- 名前にスペースが含まれるラベルは、二重引用符で囲む必要があります。
- 以前のラベルを置き換えずにラベルを追加するには、[`/label`](#label)を使用します。
- ラベルを削除するには、[`/unlabel`](#unlabel)を使用します。

### `relate` {#relate}

アイテムを関連としてマークします。

対応:

- エピック
- インシデント
- イシュー

パラメータは以下のとおりです:

- `<item1> <item2>`: 関連付ける1つまたは複数のアイテム。値は、`#item`、`group/project#item`、または完全なURLの形式にする必要があります。

例: 

- 単一アイテムに関連付けます:

  ```plaintext
  /relate #123
  ```

- 複数アイテムに関連付けます:

  ```plaintext
  /relate #123 group/project#456
  ```

追加の詳細:

- 関係を削除するには、[`/unlink`](#unlink)を使用します。
- アイテムを相互にブロックするようにマークするには、[`/blocked_by`](#blocked_by)または[`/blocks`](#blocks)を使用します。

### `remove_child` {#remove_child}

子アイテムとしてアイテムを削除します。

対応:

- エピック
- イシュー
- 目標

パラメータは以下のとおりです:

- `<item>`: 子として削除するアイテム。値は、`#item`、`group/project#item`、またはアイテムのURLの形式である必要があります。

例: 

- 子アイテムを削除します:

  ```plaintext
  /remove_child #123
  ```

- URLを使用して子アイテムを削除します:

  ```plaintext
  /remove_child https://gitlab.com/group/project/-/work_items/123
  ```

### `remove_contacts` {#remove_contacts}

1つまたは複数のCRMの連絡先を削除します。

対応:

- イシュー

パラメータは以下のとおりです:

- `[contact:email1@example.com]`: `contact:email@example.com`形式の1つまたは複数の連絡先メール。

例: 

- 単一の連絡先を削除します:

  ```plaintext
  /remove_contacts [contact:alex@example.com]
  ```

- 複数の連絡先を削除します:

  ```plaintext
  /remove_contacts [contact:alex@example.com] [contact:sam@example.com]
  ```

追加の詳細:

- 詳細については、[CRMの連絡先](../crm/_index.md)を参照してください。

### `remove_due_date` {#remove_due_date}

期限を削除します。

対応:

- エピック
- インシデント
- イシュー
- タスク
- 主な成果

例: 

- 期限を削除します:

  ```plaintext
  /remove_due_date
  ```

追加の詳細:

- 期限を追加または置き換えるには、[`/due`](#due)を使用します。

### `remove_email` {#remove_email}

{{< history >}}

- GitLab 18.10で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/350460)になりました。機能フラグ`issue_email_participants`は削除されました。
- タスクでは、GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/266746)されました。

{{< /history >}}

最大6人のメール参加者を削除します。

対応:

- インシデント
- イシュー
- タスク
- チケット

パラメータは以下のとおりです:

- `email1 email2`: スペースで区切られた1つまたは複数のメールアドレス。

例: 

- 単一のメール参加者を削除します:

  ```plaintext
  /remove_email alex@example.com
  ```

- 複数のメール参加者を削除します:

  ```plaintext
  /remove_email alex@example.com sam@example.com
  ```

追加の詳細:

- イシューテンプレート、マージリクエスト、またはエピックではサポートされていません。
- 詳細については、[メール参加者](service_desk/external_participants.md)を参照してください。

### `remove_estimate` {#remove_estimate}

時間見積もりを削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

例: 

- 時間見積もりを削除します:

  ```plaintext
  /remove_estimate
  ```

追加の詳細:

- `/remove_time_estimate`は`/remove_estimate`のエイリアスです。
- 見積もりを追加または置き換えるには、[`/estimate`](#estimate)を使用します。

### `remove_iteration` {#remove_iteration}

イテレーションを削除します。

対応:

- インシデント
- イシュー

例: 

- イテレーションを削除します:

  ```plaintext
  /remove_iteration
  ```

追加の詳細:

- イテレーションを設定するには、[`/iteration`](#iteration)を使用します。

### `remove_milestone` {#remove_milestone}

{{< history >}}

- GitLab 18.2でエピック向けに[導入](https://gitlab.com/groups/gitlab-org/-/work_items/329)されました。

{{< /history >}}

マイルストーンを削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

例: 

- マイルストーンを削除します:

  ```plaintext
  /remove_milestone
  ```

追加の詳細:

- マイルストーンを設定するには、[`/milestone`](#milestone)を使用します。

### `remove_parent` {#remove_parent}

アイテムから親を削除します。

対応:

- エピック
- イシュー
- タスク
- 主な成果

例: 

- 親を削除します:

  ```plaintext
  /remove_parent
  ```

追加の詳細:

- 親アイテムを設定するには、[`/set_parent`](#set_parent)を使用します。

### `remove_time_spent` {#remove_time_spent}

費やした時間を削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

例: 

- 費やした時間を削除します:

  ```plaintext
  /remove_time_spent
  ```

追加の詳細:

- 消費時間を追加するには、[`/spend`](#spend)を使用します。

### `remove_zoom` {#remove_zoom}

イシューからZoomミーティングを削除します。

対応:

- イシュー

例: 

- Zoomミーティングを削除します:

  ```plaintext
  /remove_zoom
  ```

追加の詳細:

- Zoomミーティングを追加するには、[`/zoom`](#zoom)を使用します。

### `reopen` {#reopen}

作業アイテムを再度開きます。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- 作業アイテムを再度開きます:

  ```plaintext
  /reopen
  ```

追加の詳細:

- 作業アイテムを閉じるには、[`/close`](#close)を使用します。

### `request_review` {#request_review}

{{< history >}}

- コードレビューフロー向けの`-lite`オプションおよび`-standard`オプションは、GitLab 19.7で`duo_code_review_standard_flow`という[機能フラグ](../../administration/feature_flags/_index.md)を使用した[ベータ](../../policy/development_stages_support.md#beta)として[導入](https://gitlab.com/groups/gitlab-org/-/work_items/23598)されました。デフォルトでは有効になっています。

{{< /history >}}

レビュアーを割り当てるか、1人または複数のユーザー名に新しいレビューをリクエストします。

> [!flag]
> `-lite`オプションおよび`-standard`オプションの利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

対応:

- マージリクエスト

パラメータは以下のとおりです:

- `@user1 @user2`: レビューをリクエストする1つまたは複数のユーザー名。ユーザー名には`@`というプレフィックスを付ける必要があります。
- `me`: 自分自身からレビューをリクエストします。
- `-lite`または`-standard`: `@GitLabDuo`専用に、使用する[レビューレベル](../duo_agent_platform/flows/foundational_flows/code_review/_index.md#review-level)を指定します。ベータ版。

例: 

- 単一ユーザー名からのレビューをリクエストします:

  ```plaintext
  /request_review @alex
  ```

- GitLab DuoにStandardレビューをリクエストする:

  ```plaintext
  /request_review @GitLabDuo -standard
  ```

- 複数ユーザー名からのレビューをリクエストします:

  ```plaintext
  /request_review @alex @sam
  ```

- 自分自身からレビューをリクエストします:

  ```plaintext
  /request_review me
  ```

追加の詳細:

- [`/assign_reviewer`](#assign_reviewer)または`/reviewer`を使用して呼び出すこともできます。
- ユーザーがまだレビュアーでない場合は、そのユーザーをレビュアーとして割り当てます。
- ユーザーがすでにレビュアーである場合は、そのユーザーに新しいレビューをリクエストします（レビューの状態がリセットされ、通知が送信されます）。
- `-lite`オプションおよび`-standard`オプションは、`@GitLabDuo`にレビューをリクエストする場合にのみ適用されます。オプションを指定しない場合、GitLab Duoはプロジェクトのデフォルトのレビューレベルを使用します。
- `-standard`オプションは、[実験的機能およびベータ機能](../duo_agent_platform/turn_on_off.md#turn-on-beta-and-experimental-features)が有効になっていて、プロジェクトでStandardレビューが許可されている場合にのみ使用できます。それ以外の場合、クイックアクションは失敗します。
- 詳細については、[レビューをリクエスト](merge_requests/reviews/_index.md#request-a-review)を参照してください。

### `run_pipeline` {#run_pipeline}

{{< history >}}

- GitLab 18.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/212811)されました。

{{< /history >}}

マージリクエストの新しいパイプラインを実行します。

対応:

- マージリクエスト

例: 

- 新しいパイプラインを実行します:

  ```plaintext
    /run_pipeline
  ```

追加の詳細:

- パイプラインは非同期でトリガーされ、コマンドの実行後すぐに表示されます。
- マージリクエストのパイプラインを作成する権限が必要です。
- これを他のクイックアクションと組み合わせることができます。たとえば、パイプラインを実行して自動マージを設定するには、以下のようにします:

  ```plaintext
    /run_pipeline
    /merge
  ```

### `set_parent` {#set_parent}

{{< history >}}

- イシューのエイリアス`/epic`（GitLab 17.10で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/514942)）。

{{< /history >}}

親アイテムを設定します。

対応:

- エピック
- イシュー
- タスク
- 主な成果

パラメータは以下のとおりです:

- `<item>`: 親アイテム。値は、`#IID`、参照、またはアイテムへのURLの形式にする必要があります。

例: 

- 参照で親を設定します:

  ```plaintext
  /set_parent #123
  ```

- URLを使用して親を設定します:

  ```plaintext
  /set_parent https://gitlab.com/group/project/-/work_items/123
  ```

追加の詳細:

- イシューの場合、`/epic`は`/set_parent`のエイリアスです。
- 親アイテムを削除するには、[`/remove_parent`](#remove_parent)を使用します。

### `severity` {#severity}

インシデントの重大度を設定します。

対応:

- インシデント

パラメータは以下のとおりです:

- `<severity>`: 重大度レベル。利用可能なオプションは以下のとおりです:
  - `S1`
  - `S2`
  - `S3`
  - `S4`
  - `critical`
  - `high`
  - `medium`
  - `low`
  - `unknown`

例: 

- 重大度をクリティカルに設定します:

  ```plaintext
  /severity critical
  ```

- S表記を使用して重大度を設定します:

  ```plaintext
  /severity S1
  ```

### `shrug` {#shrug}

コメントに`¯\_(ツ)_/¯`を追加します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- 肩をすくめるジェスチャーを追加します:

  ```plaintext
  /shrug
  ```

### `spend` {#spend}

費やした時間を追加または減算します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト

パラメータは以下のとおりです:

- `<time>`: 追加または削除する時間。例: `1mo 2w 3d 4h 5m`。時間を差し引くには、負の値を使用します。
- `[<date>]`: オプション。時間が費やされた日付。

例: 

- 費やした時間を追加します:

  ```plaintext
  /spend 1mo 2w 3d 4h 5m
  ```

- 費やした時間を差し引きます:

  ```plaintext
  /spend -1h 30m
  ```

- 特定の日付に費やした時間を追加します:

  ```plaintext
  /spend 1mo 2w 3d 4h 5m 2018-08-26
  ```

追加の詳細:

- `/spend_time`は`/spend`のエイリアスです。
- 費やした時間を削除するには、[`/remove_time_spent`](#remove_time_spent)を使用します。
- 詳細については、[タイムトラッキング](time_tracking.md)を参照してください。

### `status` {#status}

ステータスを設定します。

対応:

- イシュー
- タスク

パラメータは以下のとおりです:

- `<value>`: ステータス値。利用可能なオプションには、ネームスペースに設定されたステータスオプションが含まれます。

例: 

- ステータスを設定します:

  ```plaintext
  /status "In Progress"
  ```

追加の詳細:

- 詳細については、[ステータス](../work_items/status.md)を参照してください。

### `submit_review` {#submit_review}

保留中の[レビュー](merge_requests/reviews/_index.md#submit-a-review)を送信します。

対応:

- マージリクエスト

例: 

- レビューを送信します:

  ```plaintext
  /submit_review
  ```

  ```plaintext
  /submit_review reviewed
  ```

- レビューを送信して承認します:

  ```plaintext
  /submit_review approve
  ```

- レビューを送信し、[変更をリクエスト](merge_requests/reviews/_index.md#prevent-merge-when-you-request-changes)します:

  ```plaintext
  /submit_review requested_changes
  ```

### `subscribe` {#subscribe}

作業アイテムの通知をサブスクライブします。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- 通知をサブスクライブします:

  ```plaintext
  /subscribe
  ```

追加の詳細:

- 通知のサブスクライブを停止するには、[`/unsubscribe`](#unsubscribe)を使用します。

### `tableflip` {#tableflip}

コメントに`(╯°□°)╯︵ ┻━┻`を追加します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- テーブルフリップを追加します:

  ```plaintext
  /tableflip
  ```

### `target_branch` {#target_branch}

マージリクエストのターゲットブランチを設定します。

対応:

- マージリクエスト

パラメータは以下のとおりです:

- `<local branch name>`: ターゲットブランチの名前。

例: 

- ターゲットブランチを設定します:

  ```plaintext
  /target_branch main
  ```

### `timeline` {#timeline}

インシデントにタイムラインイベントを追加します。

対応:

- インシデント

パラメータは以下のとおりです:

- `<timeline comment> | <date(YYYY-MM-DD)> <time(HH:MM)>`: タイムラインのコメント、日付、時刻。区切り文字は`|`。

例: 

- タイムラインイベントを追加します:

  ```plaintext
  /timeline DB load spiked | 2022-09-07 09:30
  ```

### `title` {#title}

タイトルを変更します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `<new title>`: 作業アイテムの新しいタイトル。

例: 

- タイトルを変更します:

  ```plaintext
  /title New title for this item
  ```

### `todo` {#todo}

自分用のTo-Doアイテムを追加します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- To-Doを追加します:

  ```plaintext
  /todo
  ```

### `type` {#type}

作業アイテムを特定のタイプに変換します。

対応:

- イシュー
- 主な成果
- 目標
- タスク

パラメータは以下のとおりです:

- `<type>`: 変換先のタイプ。利用可能なオプションは以下のとおりです:
  - `issue`
  - `task`
  - `objective`
  - `key result`

例: 

- イシューに変換します:

  ```plaintext
  /type issue
  ```

- タスクに変換します:

  ```plaintext
  /type task
  ```

追加の詳細:

- イシューをエピックまたはインシデントに変換するには、[`/promote_to`](#promote_to)を使用します。
- `/type Epic`も`/promote_to Epic`と同様に、イシューをエピックに変換します。

### `unapprove` {#unapprove}

マージリクエストの承認を取り消します。

対応:

- マージリクエスト

例: 

- マージリクエストの承認を取り消します:

  ```plaintext
  /unapprove
  ```

追加の詳細:

- マージリクエストを承認するには、[`/approve`](#approve)を使用します。

### `unassign` {#unassign}

{{< history >}}

- GitLab 18.2でエピック向けに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/551805)されました。

{{< /history >}}

担当者を削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `@user1 @user2`: オプション。割り当てを解除する1つまたは複数のユーザー名。指定しない場合は、すべての担当者が削除されます。

例: 

- 特定の担当者を削除します:

  ```plaintext
  /unassign @alex @sam
  ```

- すべての担当者を削除します:

  ```plaintext
  /unassign
  ```

追加の詳細:

- 担当者を追加するには、[`/assign`](#assign)を使用します。
- 担当者を置き換えるには、[`/reassign`](#reassign)を使用します。

### `unassign_reviewer` {#unassign_reviewer}

レビュアーを削除します。

対応:

- マージリクエスト

パラメータは以下のとおりです:

- `@user1 @user2`: オプション。レビュアーとして削除する1つまたは複数のユーザー名。指定しない場合は、すべてのレビュアーが削除されます。
- `me`: 自分自身をレビュアーから削除します。

例: 

- 特定のレビュアーを削除します:

  ```plaintext
  /unassign_reviewer @alex @sam
  ```

- 自分自身をレビュアーから削除します:

  ```plaintext
  /unassign_reviewer me
  ```

- すべてのレビュアーを削除します:

  ```plaintext
  /unassign_reviewer
  ```

追加の詳細:

- `/remove_reviewer`は`/unassign_reviewer`のエイリアスです。
- レビュアーを割り当てするには、[`/assign_reviewer`](#assign_reviewer)を使用します。
- レビュアーを置き換えるには、[`/reassign_reviewer`](#reassign_reviewer)を使用します。

### `unlabel` {#unlabel}

ラベルを削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `~label1 ~label2`: オプション。削除するラベル名を1つ以上指定します。指定しない場合、すべてのラベルが削除されます。

例: 

- 特定のラベルを削除します:

  ```plaintext
  /unlabel ~bug ~"high priority"
  ```

- すべてのラベルを削除します:

  ```plaintext
  /unlabel
  ```

追加の詳細:

- 名前にスペースが含まれるラベルは、二重引用符で囲む必要があります。
- `/remove_label`は`/unlabel`のエイリアスです。
- ラベルを追加するには、[`/label`](#label)を使用します。
- ラベルを置き換えるには、[`/relabel`](#relabel)を使用します。

### `unlink` {#unlink}

{{< history >}}

- GitLab 17.8で、タスク、目標、主な成果向けに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/481851)されました。

{{< /history >}}

別の作業アイテムへのリンクを削除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

パラメータは以下のとおりです:

- `<item>`: リンクを解除する作業アイテム。値は、`#item`、`group/project#item`、または完全なURLの形式にする必要があります。マージリクエストの場合は、`!merge_request`、`group/project!merge_request`、またはマージリクエストのURLを使用します。

例: 

- 作業アイテムのリンクを解除します:

  ```plaintext
  /unlink #123
  ```

- URLを使用して作業アイテムのリンクを解除します:

  ```plaintext
  /unlink https://gitlab.com/group/project/-/work_items/123
  ```

- マージリクエスト間のブロック関係を削除する:

  ```plaintext
  /unlink !456
  ```

追加の詳細:

- 作業アイテム間の関係を設定するには、[`/relate`](#relate) 、[`/blocks`](#blocks) 、または[`/blocked_by`](#blocked_by)を使用します。

### `unlock` {#unlock}

ディスカッションのロックを解除します。

対応:

- エピック
- イシュー
- マージリクエスト

例: 

- ディスカッションのロックを解除します:

  ```plaintext
  /unlock
  ```

追加の詳細:

- ディスカッションをロックするには、[`/lock`](#lock)を使用します。

### `unsubscribe` {#unsubscribe}

作業アイテムの通知の登録を解除します。

対応:

- エピック
- インシデント
- イシュー
- マージリクエスト
- タスク
- 目標
- 主な成果

例: 

- 通知の登録を解除します:

  ```plaintext
  /unsubscribe
  ```

追加の詳細:

- 通知を登録するには、[`/subscribe`](#subscribe)を使用します。

### `weight` {#weight}

ウェイトを設定します。

対応:

- イシュー
- タスク

パラメータは以下のとおりです:

- `<value>`: ウェイト値。有効な値は、`0`、`1`、または`2`のような整数です。

例: 

- ウェイトを設定:

  ```plaintext
  /weight 3
  ```

### `zoom` {#zoom}

Zoomミーティングをイシューまたはインシデントに追加します。

対応:

- インシデント
- イシュー

パラメータは以下のとおりです:

- `<Zoom URL>`: ZoomミーティングのURL。

例: 

- Zoomミーティングを追加:

  ```plaintext
  /zoom https://zoom.us/j/123456789
  ```

追加の詳細:

- GitLab Premiumのユーザーは、[Zoomリンクをインシデントに追加する](../../operations/incident_management/linked_resources.md#link-zoom-meetings-from-an-incident)際に、短い説明を追加できます。
- Zoomミーティングを削除するには、[`/remove_zoom`](#remove_zoom)を使用します。

## コミットコメント {#commit-comments}

個々のコミットにコメントするときに、クイックアクションを使用できます。これらのクイックアクションは、コミットコメントスレッドでのみ機能し、コミットメッセージやその他のGitLabコンテキストでは機能しません。

コミットコメントでクイックアクションを使用するには、以下の手順に従います:

1. コミットリスト、マージリクエスト、またはその他のコミットリンクからコミットを選択して、コミットページに移動します。
1. コミットページの1番下にあるコメントフォームで、クイックアクションを入力します。
1. **コメント**を選択します。

次のクイックアクションは、コミットコメントに適用できます:

### `tag` {#tag}

コメントされたコミットを指すGitのタグを作成します。

パラメータは以下のとおりです:

- `v1.2.3`: タグ名。
- `<message>`: オプション。タグのメッセージ。

例: 

- メッセージ付きのタグを作成します:

  ```plaintext
  Ready for release after security fix.
  /tag v2.1.1 Security patch release
  ```

  このコメントは、メッセージ「Security patch release」で、コミットを指す`v2.1.1`というGitタグ名を作成します。

追加の詳細:

- タグの作成は、プロジェクトごとにレート制限されており、デフォルトでは30分あたり100リクエストです。管理者は、`tags_create_limit`の[アプリケーション設定](../../api/settings.md#available-settings)でこの制限を変更できます。
- この制限は、[REST API](../../api/tags.md#create-a-new-tag)、GraphQLの`tagCreate`ミューテーション、UIでのタグ作成、およびこのクイックアクションの間で共有されます。
- 制限を超えた場合、コメントは追加されますが、タグは作成されません。

## トラブルシューティング {#troubleshooting}

### クイックアクションが実行されない {#quick-action-isnt-executed}

クイックアクションを実行しても何も起こらない場合は、クイックアクションを入力時にオートコンプリートボックスに表示されるかどうかを確認してください。表示されない場合は、次の可能性があります:

- クイックアクションに関連する機能は、サブスクリプションプランまたはグループやプロジェクトのユーザーロールに基づいて使用できない可能性があります。
- クイックアクションに必要な条件が満たされていません。たとえば、ラベルのないイシューで`/unlabel`を実行している場合などです。
