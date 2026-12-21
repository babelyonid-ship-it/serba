---
stage: Software Supply Chain Security
group: Compliance
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: 監査イベントの管理
description: CSVエンコードやユーザーの代理を含む、GitLabインスタンスの監査イベントを表示、エクスポート、管理します。
---

[監査イベント](../../user/compliance/audit_events.md)に加えて、管理者は追加機能にアクセスできます。

## インスタンス監査イベント {#instance-audit-events}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

GitLabインスタンス全体にわたるユーザーアクションに関する監査イベントを表示できます。インスタンスの監査イベントを表示するには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**モニタリング** > **監査イベント**を選択します。
1. 次の条件でフィルタリングします:
   - アクションを実行したプロジェクトのメンバー（ユーザー）
   - グループ
   - プロジェクト
   - 日付範囲

インスタンスの監査イベントには、[インスタンス監査イベントAPI](../../api/audit_events.md#instance-audit-events)を使用してアクセスすることもできます。

## 監査イベントをエクスポートする {#exporting-audit-events}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

{{< history >}}

- GitLab 16.2で[導入された](https://gitlab.com/gitlab-org/gitlab/-/issues/418185)インスタンス監査イベントのエンティティタイプ`Gitlab::Audit::InstanceScope`。

{{< /history >}}

インスタンス監査イベントの現在の表示内容（フィルターを含む）を、CSV（カンマ区切り値）ファイルとしてエクスポートできます。インスタンス監査イベントをCSVにエクスポートするには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**モニタリング** > **監査イベント**を選択します。
1. 使用する検索フィルターを選択します。
1. **CSVとしてエクスポート**を選択します。

CSVファイルをダウンロードするための確認ダイアログが表示されます。エクスポートできるCSVは最大100,000件のイベントに制限されています。この制限に達すると、残りのレコードは切り捨てられます。

### 監査イベントCSVのエンコード {#audit-event-csv-encoding}

エクスポートされたCSVファイルは次のようにエンコードされます:

- `,`を列区切り文字として使用します
- 必要に応じて、`"`でフィールドを囲みます
- `\n`は行を区切るために使用されます。

最初の行にはヘッダーが含まれます。ヘッダーと各項目とその値の説明を次の表に示します:

| 列                | 説明                                                                        |
| --------------------- | ---------------------------------------------------------------------------------- |
| **ID**                | 監査イベントの`id`。                                                                  |
| **Author ID**         | 作成者のID。                                                                  |
| **Author Name**       | 作成者のフルネーム。                                                           |
| **Entity ID**         | スコープのID。                                                                   |
| **Entity Type**       | スコープのタイプ（`Project`、`Group`、`User`、または`Gitlab::Audit::InstanceScope`）。 |
| **Entity Path**       | スコープのパス。                                                                 |
| **Target ID**         | ターゲットのID。                                                                  |
| **Target Type**       | ターゲットのタイプ。                                                                |
| **Target Details**    | ターゲットの詳細。                                                             |
| **Action**            | アクションの説明。                                                         |
| **IP Address**        | アクションを実行した作成者のIPアドレス。                                 |
| **Created At (UTC)**  | `YYYY-MM-DD HH:MM:SS`の形式で表示されます。                                                |

すべての項目は、`created_at`の昇順で並べ替えられます。

## ユーザーの代理 {#user-impersonation}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

ユーザーの[代理](../admin_area.md#user-impersonation)として操作が行われると、そのアクションは次の追加情報とともに監査イベントとして記録されます:

- 監査イベントには、代理操作を行った管理者の情報が含まれます。
- 管理者による代理セッションの開始時と終了時に、追加の監査イベントが記録されます。

![ユーザーが代理された監査イベント。](img/impersonated_audit_events_v15_7.png)

## タイムゾーン {#time-zones}

タイムゾーンと監査イベントの詳細については、[タイムゾーン](../../user/compliance/audit_events.md#time-zones)を参照してください。

## 監査イベントにコントリビュートする {#contribute-to-audit-events}

監査イベントへのコントリビュートについては、[監査イベントにコントリビュートする](../../user/compliance/audit_events.md#contribute-to-audit-events)を参照してください。
