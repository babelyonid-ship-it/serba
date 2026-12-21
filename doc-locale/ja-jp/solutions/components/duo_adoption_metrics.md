---
stage: Solutions Architecture
group: Solutions Architecture
info: This page is owned by the Solutions Architecture team.
description: CIベースのデータ収集パイプライン、GraphQL APIクライアント、Duo分析ダッシュボードを使用して、GitLab Duoの導入・使用状況を測定および可視化します。
title: GitLab Duo導入メトリクスと分析
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

## GitLab Duo導入メトリクスと分析 {#gitlab-duo-adoption-metrics--analytics}

このプロジェクトでは、次の要素を組み合わせて、GitLab Duoの使用状況をエンドツーエンドで分析します:

- **Duo GraphQLデータ収集** – GitLab GraphQL APIクライアントを基盤とし、Duoコレクタースクリプトを呼び出す汎用Pythonオーケストレーター。
- **Duo使用状況メトリクスパイプライン** – GitLabグループのDuo使用状況データを定期的に収集および集計するCIジョブ。
- **Duo分析ダッシュボード** – GitLab Pagesでホストされ、Duoの導入状況、使用強度、エンゲージメントのトレンドを示すダッシュボード。

## はじめに {#getting-started}

次の**プロジェクトCI/CD変数**を設定することで、実行する分析パイプラインを制御できます:

| 変数 | Duo設定 | 説明 |
|----------|-----------|-------------|
| `ENABLE_DUO_METRICS` | `"true"` | Duo AIメトリクスパイプラインを有効または無効にします。 |
| `ENABLE_PROJECT_METRICS` | `"false"` | Duoの導入状況のみを重視する場合には、従来のプロジェクト中心のメトリクスを無効にします。 |
| `DUO_TOKEN` | `TOKEN VALUE` | Duoの使用状況の収集に使用する、`read_api`および`ai_features`権限を持つパーソナルアクセストークン。 |
| `GROUP_PATH` | `example_group` | Duoメトリクスの収集対象となるトップレベルグループまたはサブグループのパス。 |

**クイックスタートの手順**

1. このリポジトリをフォークします。
1. **プロジェクトの設定 → CI/CD → 変数**に移動します。
1. 上記の変数を追加し、環境に適した値を指定します。
1. 任意の間隔でスケジュールされたパイプラインを設定します。Duoの使用状況の収集は負荷が高くなる可能性があるため、1日1回の実行をおすすめします。
1. スケジュールされたパイプラインを手動で実行するか、スケジュールに従って実行されるのを待ちます。
1. パイプラインが完了したら、**デプロイ → Pages**にある**Pages**アプリケーションを開き、Duo分析ダッシュボードにアクセスします。

## GitLab Pagesへのデプロイ（Duoメトリクス） {#gitlab-pages-deployment-duo-metrics}

Duoメトリクスが有効になっている場合、Duoパイプラインの完了後にPagesへのデプロイが自動的に行われます:

- **Duoメトリクスパイプライン** → `https://your-username.gitlab.io/project-name/duo-metrics/`のようなURLにデプロイします。
- **メインランディングページ** → `https://your-username.gitlab.io/project-name/`からアクセスでき、使用可能なダッシュボードへのリンクが表示されます。

ランディングページは、どのダッシュボードが存在するかを自動的に検出し、`ENABLE_DUO_METRICS="true"`の場合、Duo関連のリンクを表示します。

## ローカル開発とテスト {#local-development--testing}

Duo分析をローカルでテストする場合（CIなし）:

1. Pythonおよび依存関係がインストールされていることを確認します（たとえば、リポジトリルートで`poetry install`を実行します）。
1. ローカルの`.env`またはShellセッションで、必要な環境変数を設定します:
   - `DUO_TOKEN`
   - `GROUP_PATH`
1. 汎用オーケストレータースクリプトを実行して、Duoのraw使用状況データを収集します:

```shell
python ai_raw_data_collection.py
```

1. 生成されたメトリクスを、ローカルの`public/`または`docs/`フォルダー（設定によって異なります）で確認するか、ソリューションコンポーネントプロジェクトドキュメントに記載されている方法に従って、ローカルでダッシュボードを実行します。

## Duoダッシュボードの機能 {#duo-dashboard-features}

Duo分析ダッシュボードは、GitLab Duoの導入状況とAIの使用パターンに焦点を当てており、次の内容が含まれます:

- **ライセンスおよび導入状況分析** – Duoへのアクセス権を持つユーザー数と、実際に使用しているユーザー数を追跡します。
- **コード提案の分析** – AIアシストコーディングの採用率、提案数、言語別の分布を監視します。
- **Duo Chatの分析** – チャットでのやり取り、ユーザーコホート、会話数を表示します。
- **ユーザーエンゲージメント分析** – 使用レベル（非アクティブ、試用、継続利用、頻繁）ごとにユーザーをセグメント化します。
- **言語およびワークフロー別のパフォーマンス** – プログラミング言語やワークフローごとに、Duoの有効性（採用率、提案の使用状況など）を分析します。

これらのメトリクスは、Duo関連のシグナルからのみ算出されています。このダッシュボードを使用するために、従来のプロジェクトメトリクスは必要ありません。

## Duo使用状況データ収集パイプライン {#duo-usage-data-collection-pipeline}

Duo導入メトリクスは、次の要素に依存するCI駆動のデータ収集パイプラインによって作成されます:

- **汎用Pythonオーケストレーター**: `ai_raw_data_collection.py`
- 再利用可能な**GitLab GraphQL APIクライアント**: `gitlab_graphql_api`

### オーケストレーター：`ai_raw_data_collection.py` {#orchestrator-ai_raw_data_collectionpy}

スクリプト`ai_raw_data_collection.py`は、次の役割を担います:

- 環境変数/CI変数（`GROUP_PATH`、`DUO_TOKEN`、パイプライン設定など）を読み取る。
- Duoの具体的な使用状況クエリを実装した、1つ以上の**コレクタースクリプト**を呼び出す。
- 次の処理の調整:
  - グループおよびプロジェクト間でのページネーション。
  - Duoの使用状況イベントに対する日時ウィンドウまたはサンプリング戦略。
  - 一貫性のある分析に適した形式（例: CSV/JSON）に結果を正規化する。
- 収集されたデータを、Duoダッシュボードやダウンストリームの集計ステップで使用される場所に書き込む。

これは、Duoのraw使用状況データを収集するための**汎用的なエントリポイント**として機能します。そのため、次のことが可能です:

- CI設定を変更せずに、Duo関連の新しいコレクターを追加する。
- 環境変数またはCIジョブを使用して、実行するコレクターを制御する。

### GitLab GraphQL APIクライアントとコレクション {#gitlab-graphql-api-client--collections}

Duo関連のすべてのGraphQLロジックは、`gitlab_graphql_api` Pythonパッケージにカプセル化されており、特に次の配下にあります:

- `gitlab_graphql_api > collections`

キーとなるアイデア:

- **GraphQLクライアントの抽象化** – 中央のクライアントが、GitLab GraphQLエンドポイントに対する認証、ページネーション、エラー処理を一元的に担います。
- **コレクションクラス** – `collections`モジュールは、構造化されたデータを取得するためのメソッドを公開する、より高レベルの抽象化（「プロジェクトコレクション」や「ユーザーコレクション」など）を提供します。Duoコレクターはこれらを使用して、次の処理を行います:
  - 指定された`GROUP_PATH`のグループとプロジェクトをフェッチする。
  - Duoの使用状況フィールドとAI関連のアクティビティをクエリする。
- **バージョン管理されたAPIの使用** – GitLabがDuo関連のGraphQLフィールドを改善または拡張した場合でも、オーケストレーターを変更することなく、同じコレクションAPIを拡張できます。

Duoコレクターは、これらのコレクションクラスをインポートし、必要な特定のクエリ（たとえば、AIコード提案数、チャットの使用状況イベント、ユーザーレベルの導入統計のフェッチなど）を定義します。

> **注:** Duoの使用状況に関するGraphQLのスキーマとフィールド名は、`gitlab_graphql_api > collections`配下のコレクションクラスとともに文書化されています。Duoメトリクス用に収集されたデータを拡張またはカスタマイズする場合は、これらのドキュメントを参照してください。

## Duoデータ収集を設定する {#configuring-duo-data-collection}

パイプラインはカスタマイズ可能ですが、Duoのみを対象とした一般的なセットアップでは、次の設定が必要です:

- **最小限のCI設定**:
  - `ENABLE_DUO_METRICS="true"`を設定して、Duoパイプラインを有効にします。
  - オプションで、`ENABLE_PROJECT_METRICS="false"`を設定し、Duo以外のパイプラインを無効にします。
- `ai_raw_data_collection.py`で使用される**環境変数**:

| 変数 | 説明 | 例 |
|----------|-------------|---------|
| `DUO_TOKEN` | `read_api`および`ai_features`の権限を持つトークン。Duo GraphQLクエリに使用します。 | `glpat-xxxx` |
| `GROUP_PATH` | Duoの使用状況を測定するグループまたはサブグループ。 | `"gitlab-org/your-group"` |
| `DUO_METRICS_OUTPUT_DIR` | オプション。Duoのraw使用状況データの出力先ディレクトリ。 | `"duo-metrics/raw"` |

これらを設定すると、`ai_raw_data_collection.py`を実行するCIジョブは次の処理を行います:

1. `gitlab_graphql_api`コレクションを使用して、指定されたグループのDuo使用状況データをクエリします。
1. Duoのraw使用状況アーティファクトを書き込みます。このデータは、次の用途に使用できます:
   - レポートとして集計する。
   - Duoダッシュボードから直接読み込む。

## Duoメトリクスを拡張する {#extending-duo-metrics}

Duo導入メトリクスを追加または改善するには:

1. 新しいDuoシグナル（たとえば、追加の使用状況カウンターや新しいAI機能）に関連するGitLab GraphQLフィールドを**特定**します。
1. 次の要件を満たすコレクタースクリプトを**更新または追加**します:
   - `gitlab_graphql_api > collections`の抽象化を使用する。
   - 既存のDuoコレクターと一貫性のある形式でデータを書き込む。
1. `ai_raw_data_collection.py`に**コレクターを組み込み**ます（または、環境変数を使用して制御します）。
1. 必要に応じて、新しいフィールドを取り込み可視化するように**ダッシュボードを更新**します。

GraphQLへのアクセスとページネーションのロジックは`gitlab_graphql_api`内にカプセル化されているため、Duoメトリクスの拡張では通常、次の点に留意します:

- オーケストレーターの変更は最小限に抑える。
- 新しいメトリクスのモデリングとダッシュボードの更新に集中する。

## リソース {#resources}

- [GitLab Duo導入メトリクスのソリューションコンポーネントプロジェクト](https://gitlab.com/gitlab-com/product-accelerator/work-streams/packaging/gitlab-graphql-api)
- `gitlab_graphql_api`パッケージと`collections`モジュール（Duo GraphQL使用パターン向け）
