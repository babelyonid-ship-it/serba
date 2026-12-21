---
stage: Verify
group: Pipeline Execution
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: インスタンスのリソース使用を制御するため、パイプライン、ジョブ、スケジュール、およびアーティファクトのCI/CD制限を設定します。
title: CI/CDの制限
---

{{< details >}}

- 提供形態: GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

多くのCI/CD関連のインスタンス制限は、[管理者エリア](../admin_area.md)を通じて管理できます。その他の制限は、インスタンスの設定をGitLab Railsコンソールから変更することによってのみ可能です。

GitLab.comは、GitLab Self-Managedのデフォルトとは異なる値を持つ場合があります。[CI/CDの制限とGitLab.comの設定](../../user/gitlab_com/_index.md#cicd)を確認してください。

## インスタンスCI/CD変数の制限 {#instance-cicd-variable-limit}

{{< history >}}

- GitLab 17.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/456845)されました。

{{< /history >}}

インスタンスの設定で定義できる[CI/CD変数](../../ci/variables/_index.md)の数には制限があります。この制限は、新しい変数が作成されるたびにチェックされます。新しい変数によって変数の総数が制限を超える場合、新しい変数は作成されません。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="定義できるインスタンスレベルのCI/CD変数の最大数" >}}の値を設定します。デフォルトは`25`です。
1. **デフォルト制限を保存**を選択します。

## dotenvファイルサイズを制限する {#limit-dotenv-file-size}

{{< history >}}

- GitLab 17.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/155791)されました。

{{< /history >}}

dotenvアーティファクトの最大サイズに制限を設定できます。この制限は、dotenvファイルがアーティファクトとしてエクスポートされるたびにチェックされます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="dotenvアーティファクトの最大サイズ(バイト)" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

制限を`0`に設定すると、無効になります。デフォルトは5 KBです。

## dotenv変数を制限する {#limit-dotenv-variables}

{{< history >}}

- GitLab 17.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/155791)されました。

{{< /history >}}

dotenvアーティファクト内の変数の最大数に制限を設定できます。この制限は、dotenvファイルがアーティファクトとしてエクスポートされるたびにチェックされます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="dotenvアーティファクトの変数の最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

制限を`0`に設定すると、無効になります。デフォルトは`20`です。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

## パイプライン変数を制限する {#limit-pipeline-variables}

{{< history >}}

- GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253433)されました。

{{< /history >}}

パイプライン内の[パイプライン変数](../../ci/variables/_index.md#pipeline-variable-limits)の数を制限できます。この制限は、パイプラインが作成されるたびにチェックされます。

各値のサイズは、[CI/CD変数の値を制限する](#limit-cicd-variable-values)によって制限されます。

カウント制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="パイプライン内のパイプライン変数の最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

この制限はデフォルトでは設定されていません。無効にするには`0`に設定します。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

## CI/CD変数の値を制限する {#limit-cicd-variable-values}

{{< history >}}

- GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253433)されました。

{{< /history >}}

CI/CD変数の値のサイズを制限できます。これらの制限は、あらゆる種類のCI/CD変数で共有されます。ファイルタイプの値は環境ではなくファイルに書き込まれるため、独自の制限があります。

これらの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、以下のいずれかの値を設定します:
   - {{< ui text="CI/CD変数の値の最大サイズ(バイト数)" >}}。
   - {{< ui text="ファイルタイプCI/CD変数の値の最大サイズ(バイト数)" >}}。
1. **デフォルト制限を保存**を選択します。

これらの制限はデフォルトでは設定されていません。無効にするには、制限を`0`に設定します。

[プラン制限API](../../api/plan_limits.md)を使用してこれらの制限を設定することもできます。

## CycloneDXアーティファクトのサイズを制限する {#limit-cyclonedx-artifact-size}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/248527)されました。

{{< /history >}}

単一の[CycloneDX SBOM](../../ci/yaml/artifacts_reports.md#artifactsreportscyclonedx)アーティファクトの最大サイズに制限を設定できます。この制限は、CycloneDXレポートがアーティファクトとしてアップロードされるたびにチェックされます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="CycloneDXアーティファクトの最大サイズ(MB)" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

代わりに[最大アーティファクトサイズ](#maximum-artifacts-size)を使用するには、制限を`0`に設定します。デフォルトは`1` MBです。

## パイプライン内のジョブの最大数 {#maximum-number-of-jobs-in-a-pipeline}

{{< history >}}

- [設定](https://gitlab.com/gitlab-org/gitlab/-/issues/287669)がGitLab Enterprise EditionからGitLab Community Editionに17.6で移動されました。

{{< /history >}}

パイプライン内のジョブの最大数を制限できます。パイプライン内のジョブの数は、パイプラインの作成時と新しいコミットステータスの作成時にチェックされます。ジョブが多すぎるパイプラインは、`size_limit_exceeded`エラーで失敗します。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="パイプラインごとの最大ジョブ数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

制限を`0`に設定すると、無効になります。デフォルトでは無効になっています。

## アクティブなパイプライン内のジョブ数 {#number-of-jobs-in-active-pipelines}

アクティブなパイプラインに含まれるジョブの総数は、プロジェクトごとに制限できます。この制限は、新しいパイプラインが作成されるたびにチェックされます。アクティブなパイプラインとは、次のいずれかの状態にあるパイプラインです。

- `created`
- `pending`
- `running`

新しいパイプラインによってジョブの総数が制限を超える場合、そのパイプラインは`job_activity_limit_exceeded`エラーで失敗します。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="現在アクティブなパイプラインの合計ジョブ数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

制限を`0`に設定すると、無効になります。デフォルトでは無効になっています。

## プロジェクトに対するCI/CDサブスクリプションの数 {#number-of-cicd-subscriptions-to-a-project}

サブスクリプションの総数は、プロジェクトごとに制限できます。この制限は、新しいサブスクリプションが作成されるたびにチェックされます。

新しいサブスクリプションによってサブスクリプションの合計数が制限を超える場合、そのサブスクリプションは無効と見なされます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="プロジェクトとの間のパイプラインサブスクリプションの最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

デフォルトでは、サブスクリプション数の制限は`2`です。制限を`0`に設定すると、無効になります。

## パイプラインスケジュール数 {#number-of-pipeline-schedules}

パイプラインスケジュールの総数は、プロジェクトごとに制限できます。この制限は、新しいパイプラインスケジュールが作成されるたびにチェックされます。新しいパイプラインスケジュールによってパイプラインスケジュールの総数が制限を超える場合、そのパイプラインスケジュールは作成されません。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="パイプラインスケジュールの最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

デフォルトでは、パイプラインスケジュール数の制限は`10`です。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

## 必要とされる依存関係の最大数 {#maximum-number-of-needs-dependencies}

単一のジョブが持つことができる必要とされる依存関係の最大数を設定できます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="ジョブが持てる必要な依存関係の最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

この制限は無効にできません。デフォルトは`50`です。

すべての必要とされる依存関係をブロックするには`0`に設定します。`needs`を使用するように設定されたジョブを含むパイプラインは、`job can only need 0 others`というエラーを返します。

## ジョブ変数を制限する {#limit-job-variables}

{{< history >}}

- GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/254701)されました。
- GitLab 19.7で`ci_job_variable_limits`という名前の[機能フラグを使用して](../feature_flags/_index.md) [変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271800)されました。デフォルトでは有効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

ジョブ内の[ジョブ変数](../../ci/jobs/job_control.md#job-variable-limits)の数を制限できます。この制限は、ユーザーが変数を含む手動ジョブを実行またはリトライするたびにチェックされます。

各値のサイズは、[CI/CD変数の値を制限する](#limit-cicd-variable-values)によって制限されます。

カウント制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="単一ジョブ内でのジョブ変数の最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

この制限はデフォルトでは設定されていません。無効にするには`0`に設定します。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

## グループおよびプロジェクトの登録済みRunner数 {#number-of-registered-runners-for-groups-and-projects}

{{< history >}}

- GitLab 17.1で、Runnerの非アクティブタイムアウトは、3か月から7日に[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/155795)されました。

{{< /history >}}

グループとプロジェクトに登録できるRunnerの総数は制限されています。新しいRunnerが登録されるたびに、GitLabは過去7日間に作成された、またはアクティブだったRunnerに対してこの制限をチェックします。Runner登録トークンで決定されるスコープの制限を超えた場合、Runnerの登録は失敗します。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、以下のいずれかの値を設定します:
   - {{< ui text="過去7日間でこのグループ内で作成されたまたはアクティブだったRunnerの最大数" >}}
   - {{< ui text="過去7日間でこのプロジェクト内で作成されたまたはアクティブだったRunnerの最大数" >}}
1. **デフォルト制限を保存**を選択します。

制限を`0`に設定すると、無効になります。

## パイプライン階層サイズを制限する {#limit-pipeline-hierarchy-size}

デフォルトでは、[パイプライン階層](../../ci/pipelines/downstream_pipelines.md)に含めることができるダウンストリームパイプラインの最大数は1,000個です。この制限を超えると、パイプラインの作成は`downstream pipeline tree is too large`というエラーで失敗します。

> [!warning]
> この制限を増やすことは推奨されません。デフォルトの制限では、過剰なリソース消費、潜在的なパイプライン再帰、およびデータベースのオーバーロードからGitLabインスタンスが保護されます。
>
> この制限を引き上げる代わりに、大規模なパイプライン階層をより小さなパイプラインに分割して、CI/CD構成を再編成してください。単一のパイプライン内のジョブまたは依存するステージ間で`needs`を使用することを検討してください。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="パイプラインの階層ツリー内のダウンストリームパイプラインの最大数" >}}の値を設定します。
1. **デフォルト制限を保存**を選択します。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

## マージトレインの並列パイプライン制限 {#merge-train-parallel-pipeline-limit}

{{< history >}}

- GitLab 19.0で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/374188)されました。

{{< /history >}}

デフォルトでは、各[マージトレイン](../../ci/pipelines/merge_trains.md)は最大20のパイプラインを並行して実行できます。この制限に達すると、パイプラインのスロットが利用可能になるまで、追加のマージリクエストがキューに入れられます。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="CI/CD制限" >}}で、{{< ui text="マージトレインごとの最大並列パイプライン数" >}}の値を設定します。最小値は`1`です。値を`1`にすると、並列処理なしでマージリクエストが順番に処理されます。
1. **デフォルト制限を保存**を選択します。

[プラン制限API](../../api/plan_limits.md)を使用してもこの制限を設定できます。

特定のプロジェクトに対して[異なる値](../../ci/pipelines/merge_trains.md#merge-train-parallel-pipeline-limit)を設定できます。

## マージトレイン削除レートの制限 {#merge-train-removal-rate-limits}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 19.7で`rate_limit_merge_train_removal`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271199)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

マージリクエストがマージトレインから削除されると、それ以降にキューに入れられたすべてのマージリクエストのパイプラインが再起動します。1人のユーザーによる繰り返しの削除は、インスタンスへの過剰な負荷につながる可能性があります。これを防ぐために、ユーザーがマージトレインからマージリクエストを削除できる頻度を制限できます。

このレート制限は、GitLab UI、[自動マージキャンセルREST APIエンドポイント](../../api/merge_requests.md#cancel-auto-merge)、または`mergeTrainsDeleteCar` GraphQLミューテーションを使用して行われた削除に適用されます。

GitLabは、すべてのプロジェクトにわたって、1分あたりのユーザーごとの削除回数をデフォルトの`30`に設定して制限します。削除のレート制限を無効にするには、制限を`0`に設定します。ユーザーが制限を超えると、マージリクエストはマージトレインに留まります。機能フラグが無効になっている間、GitLabは制限を超える削除をログに記録しますが、ブロックはしません。

制限を設定するには、[アプリケーション設定API](../../api/settings.md#update-application-settings)で`merge_train_removal_limit_per_user`を設定します。

## ジョブが実行できる最大時間 {#maximum-time-jobs-can-run}

ジョブが実行できるデフォルトの最大時間は60分です。60分を超えて実行されるジョブはタイムアウトになります。

ジョブがタイムアウトになるまでの最大実行時間は変更できます。

- 特定のプロジェクトの[プロジェクトのCI/CD設定](../../ci/pipelines/settings.md#set-a-limit-for-how-long-jobs-can-run)で。この制限は、10分から1か月の間でなければなりません。
- [Runnerの場合](../../ci/runners/configure_runners.md#set-the-maximum-job-timeout)。この制限は10分以上でなければなりません。

設定されているタイムアウト制限に関係なく、GitLabは非アクティブな期間が60分間に達したジョブをすべて終了します。非アクティブなジョブとは、新しいログまたはトレース更新を生成していないジョブのことです。

## Gitプッシュごとのパイプライン数 {#number-of-pipelines-per-git-push}

{{< history >}}

- GitLab 18.0で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/186134)されました。

{{< /history >}}

> [!warning]
> この制限を増やすことは推奨されません。多数の変更が同時にプッシュされると、GitLabインスタンスに過剰な負荷がかかり、パイプラインが大量に作成される可能性があります。

複数のタグまたはブランチなど、1回のGitプッシュで複数の変更をプッシュする場合、トリガーできるタグまたはブランチのパイプラインは、デフォルトでは4つまでです。この制限により、`git push --all`または`git push --mirror`を使用する際に、意図せず大量のパイプラインが作成されるのを防ぐことができます。

[マージリクエストパイプライン](../../ci/pipelines/merge_request_pipelines.md)は制限の対象です。Gitプッシュによって複数のマージリクエストを同時に更新する場合、制限に達するまでは、更新されたすべてのマージリクエストに対してマージリクエストパイプラインをトリガーできます。

GitLab Self-ManagedとGitLab.comのデフォルト値は`4`です。

GitLab Self-Managedインスタンスでこの制限を変更するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="各Git pushのパイプラインの制限" >}}の値を変更します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプライン作成のレート制限 {#pipeline-creation-rate-limits}

{{< history >}}

- GitLab 15.0で、`ci_enforce_throttle_pipelines_creation`という名前の[機能フラグ](../feature_flags/_index.md)と共に[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/362475)されました。デフォルトでは無効になっています。GitLab.comで有効になりました。
- 18.3で[デフォルトで有効](https://gitlab.com/gitlab-org/gitlab/-/work_items/366925)になりました。
- GitLab 18.4で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/work_items/366925)になりました。機能フラグ`ci_enforce_throttle_pipelines_creation`は削除されました。
- CI Lintのレート制限がGitLab 19.2で`ci_enforce_ci_lint_rate_limit`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/issues/599486)されました。デフォルトでは無効になっています。
- `ci_lint_limit_per_user`は、GitLab 19.5ですべてのインスタンスで[`0`にリセット](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256176)されました。
- CI Lintのレート制限は、GitLab 19.6で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264018)になりました。機能フラグ`ci_enforce_ci_lint_rate_limit`は削除されました。
- ユーザーごとの制限にカウントされる子パイプラインは、GitLab 19.6で`ci_rate_limit_child_pipelines_per_user`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/636881)されました。デフォルトでは無効になっています。
- ユーザーごとの制限にカウントされる子パイプラインは、GitLab 19.7で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/270500)になりました。機能フラグ`ci_rate_limit_child_pipelines_per_user`は削除されました。

{{< /history >}}

ユーザーとプロセスが毎分特定のパイプライン数を超えるリクエストを行えないように制限を設定できます。これらの制限は、リソースを節約し、安定性を向上させるのに役立ちます。各制限は1分後にリセットされます。

GitLabは、このセクションで次のレート制限を適用します:

- **プロジェクト、コミット、ユーザーごと**: プロジェクト、コミットSHA、およびユーザーの同じ組み合わせで作成されたパイプラインを制限します。デフォルトでは`0`（制限なし）に設定されています。[子パイプライン](../../ci/pipelines/downstream_pipelines.md#parent-child-pipelines)はこの制限にカウントされません。
- **ユーザーごと**: 子パイプラインを含む、すべてのプロジェクトにわたってユーザーが作成したパイプラインの合計数を制限します。デフォルトでは`0`（制限なし）に設定されています。
- **CI Lintリクエストのユーザーごとの制限**: すべてのプロジェクトにわたってユーザーが行った[CI Lint](../../ci/yaml/lint.md)リクエストを制限します。CI Lintリクエストは、[パイプラインをシミュレートする](../../ci/yaml/lint.md#simulate-a-pipeline)リクエストを除き、パイプライン作成の制限にはカウントされません。これらのリクエストは両方にカウントされます。

デフォルトでは、`ci_lint_limit_per_user`は`0`（制限なし）に設定されています。GitLab 19.5へのアップグレードにより、管理者が以前に制限を設定していた場合でも、すべてのインスタンスでこの値が`0`にリセットされます。CI Lintリクエストを制限する場合は、アップグレード後に値を再設定してください。

例えば、ユーザーごとの制限を`100`に設定し、ユーザーが異なるプロジェクト間で1分以内に[トリガーAPI](../../ci/triggers/_index.md)にパイプライン作成リクエストを`101`送信した場合、101番目のリクエストはブロックされます。エンドポイントへのアクセスは1分後に再度許可されます。

これらの制限はIPアドレスごとには適用されません。

制限を超過したリクエストは、`application_json.log`ファイルにログが記録されます。

### パイプラインリクエストの制限を設定 {#set-pipeline-request-limits}

前提条件: 

- 管理者アクセス権。

パイプラインリクエストの数を制限するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="ネットワーク" >}}を選択します。
1. {{< ui text="パイプライン作成レートの制限" >}}を展開します。
   - {{< ui text="プロジェクト、SHA、ユーザーごとのリクエストの最大数。1分後にリセットされます。" >}}で、同じプロジェクト、コミット、ユーザーの組み合わせのパイプラインを制限するには、`0`より大きい値を入力します。1分あたりのリクエストを無制限にするには`0`に設定します。
   - {{< ui text="ユーザーごとのリクエストの最大数。1分後にリセットされます。" >}}で、各ユーザーが作成するパイプラインの合計数を制限するには、`0`より大きい値を入力します。1分あたりのリクエストを無制限にするには`0`に設定します。
   - {{< ui text="ユーザーごとのCI Lintリクエストの最大数。1分後にリセットされます。1分あたりのリクエストを無制限にするには0に設定します。" >}}で、各ユーザーが行うCI Lintリクエストを制限するには、`0`より大きい値を入力します。
1. {{< ui text="変更を保存" >}}を選択します。

レート制限は個別に評価されます:

- プロジェクト内の同じコミットSHAに対して複数のパイプラインを作成するユーザーは、プロジェクト、ユーザー、コミットごとの制限の対象となります。
- 異なるプロジェクトまたはコミットにわたってパイプラインを作成するユーザーは、ユーザーごとの制限の対象となります。
- プロジェクトにわたってCI Lintリクエストを送信するユーザーは、CI Lintリクエストのユーザーごとの制限の対象となります。
- 制限を超えると、リクエストはブロックされます。

## ダウンストリームパイプライントリガーレートを制限する {#limit-downstream-pipeline-trigger-rate}

1つのソースから1分間にトリガーできる[ダウンストリームパイプライン](../../ci/pipelines/downstream_pipelines.md)の数を制限します。

最大ダウンストリームパイプライントリガーレート制限は、プロジェクト、ユーザー、コミットの特定の組み合わせに対して、1分間にトリガーできるダウンストリームパイプラインの数を制限します。デフォルト値は`0`です。これは、制限がないことを意味します。

この制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="最大ダウンストリームパイプライントリガーレート" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプラインキャンセルレートの制限 {#pipeline-cancellation-rate-limits}

{{< history >}}

- GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/627270)されました。

{{< /history >}}

パイプラインをキャンセルすると、その[パイプライン階層](../../ci/pipelines/downstream_pipelines.md)内のキャンセル可能なすべてのジョブが停止するため、キャンセルのコストはパイプラインのサイズに応じて増加します。1つの大規模なパイプラインであっても、プロジェクト内の多数のパイプラインに分散していても、繰り返しのキャンセルはインスタンスへの過剰な負荷につながる可能性があります。これを防ぐために、パイプラインをキャンセルできる頻度を制限できます。

このレート制限は、[パイプラインキャンセルREST API](../../api/pipelines.md#cancel-all-jobs-for-a-pipeline)、[`pipelineCancel`](../../api/graphql/reference/mutations.md#pipelinecancel) GraphQLミューテーション、またはGitLab UIを使用して行われたパイプラインのキャンセルに適用されます。この制限は、自動キャンセル(例: `auto_cancel_on_job_failure`)には適用されません。

GitLabは次の制限を適用します:

- ユーザーおよびパイプラインごと: 1分あたり`5`件のリクエストに固定されています。この制限は設定できず、常に適用されます。
- ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`120`件のリクエストです。このプロジェクトごとの制限を無効にするには、制限を`0`に設定します。ユーザーおよびパイプラインごとの制限は引き続き適用されます。

いずれかの制限を超えると、キャンセルリクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりの最大パイプラインキャンセル数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプラインリトライレートの制限 {#pipeline-retry-rate-limits}

{{< history >}}

- GitLab 19.5で`rate_limit_pipeline_retry`[機能フラグ](../feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/627233)されました。デフォルトでは無効になっています。
- GitLab 19.6で一般提供になりました。機能フラグ`rate_limit_pipeline_retry`は削除されました。

{{< /history >}}

パイプラインをリトライすると、リトライ可能なすべてのジョブがクローンされるため、リトライのコストはパイプラインのサイズに応じて増加します。1つの大規模なパイプラインであっても、プロジェクト内の多数のパイプラインに分散していても、繰り返しのリトライはインスタンスへの過剰な負荷につながる可能性があります。これを防ぐために、パイプラインをリトライできる頻度を制限できます。

このレート制限は、[パイプラインリトライREST API](../../api/pipelines.md#retry-jobs-in-a-pipeline)、[`pipelineRetry`](../../api/graphql/reference/mutations.md#pipelineretry) GraphQLミューテーション、またはGitLab UIを使用して行われたパイプラインのリトライに適用されます。この制限は、異なるコードパスを使用する[`retry`](../../ci/yaml/_index.md#retry)キーワードによってトリガーされるような自動ジョブリトライには適用されません。

GitLabは次の制限を適用します:

- ユーザーおよびパイプラインごと: 1分あたり`5`件のリクエストに固定されています。この制限は設定できず、常に適用されます。
- ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`200`件のリクエストです。このプロジェクトごとの制限を無効にするには、制限を`0`に設定します。ユーザーおよびパイプラインごとの制限は引き続き適用されます。

いずれかの制限を超えると、リトライリクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりの最大パイプラインリトライ数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプラインスケジュール管理レートの制限 {#pipeline-schedule-management-rate-limits}

{{< history >}}

- GitLab 19.6で`rate_limit_pipeline_schedule_management`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/636908)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

パイプラインスケジュールの作成、更新、削除、または所有権の取得は、プロジェクトに書き込みを行い、スケジュールの次回の実行時刻を再計算します。1人のユーザーによる繰り返しの変更は、インスタンスへの過剰な負荷につながる可能性があります。これを防ぐために、ユーザーがパイプラインスケジュールを変更できる頻度を制限できます。

このレート制限は、[パイプラインスケジュールREST API](../../api/pipeline_schedules.md)、`pipelineScheduleCreate`、`pipelineScheduleUpdate`、`pipelineScheduleDelete`、および`pipelineScheduleTakeOwnership` GraphQLミューテーション、またはGitLab UIを使用して行われた変更に適用されます。4つのアクションすべてが同じ制限にカウントされます。スケジュールを手動で実行することは[別途制限されています](../../ci/pipelines/schedules.md#run-manually)。

GitLabは、すべてのプロジェクトにわたって、1分あたりのユーザーごとの変更回数をデフォルトの`300`に設定して制限します。これらの変更のレート制限を無効にするには、制限を`0`に設定します。ユーザーが制限を超えると、GitLabは変更をブロックします。

制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="ユーザー毎の最大パイプラインスケジュールの変更回数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプライントリガートークン管理レートの制限 {#pipeline-trigger-token-management-rate-limits}

{{< history >}}

- GitLab 19.6で`rate_limit_pipeline_trigger_management`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/636907)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

パイプライントリガートークンの作成、更新、削除はプロジェクトに書き込みを行い、新しいトークンの場合はシークレットを生成して保存します。1人のユーザーによる繰り返しの変更は、インスタンスへの過剰な負荷につながる可能性があります。これを防ぐために、ユーザーがパイプライントリガートークンを変更できる頻度を制限できます。

このレート制限は、[パイプライントリガートークンREST API](../../api/pipeline_triggers.md)、`pipelineTriggerCreate`、`pipelineTriggerUpdate`、および`pipelineTriggerDelete` GraphQLミューテーション、またはGitLab UIを使用して行われた変更に適用されます。3つのアクションすべてが同じ制限にカウントされます。トークンを使用して[パイプラインをトリガーする](../../api/pipeline_triggers.md#trigger-a-pipeline-with-a-token)ことは、代わりに[パイプライン作成レートの制限](#pipeline-creation-rate-limits)の対象となります。

GitLabは、すべてのプロジェクトにわたって、1分あたりのユーザーごとの変更回数をデフォルトの`300`に設定して制限します。これらの変更のレート制限を無効にするには、制限を`0`に設定します。ユーザーが制限を超えると、GitLabは変更をブロックします。

制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="ユーザーあたりのパイプライントリガートークン変更の最大回数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## ジョブリトライと手動ジョブ実行レートの制限 {#job-retry-and-manual-job-run-rate-limits}

{{< history >}}

- GitLab 19.5で`rate_limit_job_retry`および`rate_limit_job_play`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/627273)されました。デフォルトでは無効になっています。
- GitLab 19.6で一般提供になりました。機能フラグ`rate_limit_job_retry`および`rate_limit_job_play`は[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261718)されました。

{{< /history >}}

ジョブをリトライしたり手動ジョブを実行したりすると、新しいジョブが作成され、パイプラインが再評価されるため、繰り返しのリクエストはインスタンスへの大きな負荷につながります。これを防ぐために、ジョブをリトライまたは実行できる頻度を制限できます。

これらのレート制限は、[ジョブのリトライ](../../api/jobs.md#retry-a-job)および[ジョブの実行](../../api/jobs.md#run-a-job)のREST APIエンドポイント、[`jobRetry`](../../api/graphql/reference/mutations.md#jobretry)および[`jobPlay`](../../api/graphql/reference/mutations.md#jobplay) GraphQLミューテーション、またはGitLab UIを使用して行われたジョブのリトライおよび手動ジョブの実行に適用されます。これらの制限は、CI/CD設定内の`retry:`などの自動リトライや自動ロールバックには適用されません。

GitLabは次の制限を適用します:

- ジョブリトライ、ユーザーおよびジョブごと: 1分あたり`3`件のリクエストに固定されています。設定できません。
- ジョブリトライ、ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`320`件のリクエストです。無効にするには`0`に設定します。
- 手動ジョブ実行、ユーザーおよびジョブごと: 1分あたり`3`件のリクエストに固定されています。設定できません。
- 手動ジョブ実行、ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`200`件のリクエストです。無効にするには`0`に設定します。

制限を超えると、リクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりの最大ジョブリトライ数" >}}および{{< ui text="プロジェクトあたりの最大マニュアルジョブ実行数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## パイプライン削除レートの制限 {#pipeline-deletion-rate-limits}

{{< history >}}

- GitLab 19.5で`rate_limit_pipeline_delete`[機能フラグ](../feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/627268)されました。デフォルトでは無効になっています。
- GitLab 19.6で一般提供になりました。機能フラグ`rate_limit_pipeline_delete`は[削除](https://gitlab.com/gitlab-org/gitlab/-/work_items/631179)されました。

{{< /history >}}

パイプラインを削除すると、レコードが削除される前にパイプラインツリー内のすべてのジョブがキャンセルされるため、必要な作業はパイプラインのサイズに応じて増加します。過剰な負荷からインスタンスを保護するために、ユーザーがパイプラインを削除できる頻度を制限できます。各制限は1分後にリセットされます。

このレート制限は、ユーザーが[パイプライン削除REST API](../../api/pipelines.md#delete-a-pipeline)、[`pipelineDestroy`](../../api/graphql/reference/mutations.md#pipelinedestroy) GraphQLミューテーション、またはGitLab UIを使用してパイプラインを削除する際に適用されます。これは、異なるコードパスを使用するため、[自動クリーンアップ](../settings/continuous_integration.md)、プロジェクトの削除、またはイシューの削除によって削除されるパイプラインには適用されません。

GitLabは次の制限を適用します:

- ユーザーおよびパイプラインごと: 1分あたり`5`件のリクエストに固定されています。この制限は設定できず、常に適用されます。
- ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`400`件のリクエストです。このプロジェクトごとの制限を削除するには、制限を`0`に設定します。ユーザーおよびパイプラインごとの制限は引き続き適用されます。

いずれかの制限を超えると、削除リクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりの最大パイプライン削除数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## ジョブ消去レートの制限 {#job-erasure-rate-limits}

{{< history >}}

- GitLab 19.5で`rate_limit_job_erase`[機能フラグ](../feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/627274)されました。デフォルトでは無効になっています。
- GitLab 19.6で一般提供になりました。機能フラグ`rate_limit_job_erase`は削除されました。

{{< /history >}}

ジョブを消去すると、そのアーティファクトとログが削除されます。消去リクエスト1件は小さいものですが、多数のリクエストを送信するユーザーはインスタンスに負荷をかける可能性があります。たとえば、プロジェクト内のすべてのジョブを消去するスクリプトは、1分間に数百件のリクエストを送信する可能性があります。この負荷からインスタンスを保護するために、ユーザーがジョブを消去する頻度を制限できます。

このレート制限は、[ジョブの消去REST API](../../api/jobs.md#erase-a-job)またはGitLab UIを使用して行われたジョブの消去に適用されます。

GitLabは次の制限を適用します:

- ユーザーおよびジョブごと: 1分あたり`5`件のリクエストに固定されています。この制限は設定できず、常に適用されます。
- ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`400`件のリクエストです。このプロジェクトごとの制限を無効にするには、制限を`0`に設定します。ユーザーおよびジョブごとの制限は引き続き適用されます。

いずれかの制限を超えると、消去リクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりのジョブ消去の最大数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## ジョブキャンセルレートの制限 {#job-cancellation-rate-limits}

{{< history >}}

- GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/627274)されました。

{{< /history >}}

多数のキャンセルリクエストを送信する単一のユーザーは、インスタンスに大きな負荷をかける可能性があります。これを防ぐために、各ユーザーが送信できるキャンセルリクエストの数を制限できます。

このレート制限は、[ジョブのキャンセルREST API](../../api/jobs.md#cancel-a-job)、[`jobCancel`](../../api/graphql/reference/mutations.md#jobcancel) GraphQLミューテーション、またはGitLab UIを使用して行われたジョブのキャンセルに適用されます。この制限は、[パイプライン全体をキャンセルする](#pipeline-cancellation-rate-limits)一環としてキャンセルされるジョブには適用されません。これには独自の制限があります。また、冗長なパイプラインの自動キャンセルなどの自動キャンセルにも適用されません。

GitLabは次の制限を適用します:

- ユーザーおよびジョブごと: 1分あたり`5`件のリクエストに固定されています。この制限は設定できず、常に適用されます。
- ユーザーおよびプロジェクトごと: 設定可能で、デフォルトは1分あたり`150`件のリクエストです。このプロジェクトごとの制限を無効にするには、制限を`0`に設定します。ユーザーおよびジョブごとの制限は引き続き適用されます。

いずれかの制限を超えると、キャンセルリクエストはブロックされます。

ユーザーおよびプロジェクトごとの制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="プロジェクトあたりの最大ジョブキャンセル数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## Runnerジョブ一覧レートの制限 {#runner-job-list-rate-limits}

{{< history >}}

- GitLab 19.6で`ci_rate_limit_runner_job_list_completed_statuses`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268206)されました。デフォルトでは無効になっています。
- REST APIについては、GitLab 19.6で`ci_rate_limit_rest_runner_job_list_completed_statuses`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268904)されました。デフォルトでは無効になっています。
- 制限の適用は、GitLab 19.6で`ci_enforce_runner_job_list_completed_statuses_limit`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268904)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

完了ステータスでフィルター処理されたRunnerのジョブを一覧表示する繰り返しリクエストは、インスタンスに大きな負荷をかける可能性があります。これを防ぐために、各ユーザーが送信できるこれらのリクエストの数を制限できます。

このレート制限は次に適用されます:

- `statuses`引数に`SUCCESS`、`FAILED`、または`CANCELED`が含まれる場合の、[`CiRunner`](../../api/graphql/reference/objects.md#cirunner) GraphQLタイプの`jobs`フィールド。
- `status`属性が`success`、`failed`、または`canceled`である場合の、[Runnerが処理したすべてのジョブを一覧表示する](../../api/runners.md#list-all-jobs-processed-by-a-runner)REST APIエンドポイント。

この制限は、他のステータスのみでフィルター処理されたリクエスト、またはステータスでフィルター処理されていないリクエストには適用されません。保留中など、Runnerのジョブが持つことのできないステータスは、どのジョブとも一致しません。

GitLabは次の制限を適用します:

- ユーザーごと: 設定可能で、デフォルトは1分あたり`330`件のリクエストです。

両方のAPIへのリクエストは、同じユーザーごとの制限にカウントされます。制限を`0`に設定すると、無効になります。制限を超えると、REST APIは`429 Too Many Requests`を返し、GraphQLは`jobs`フィールドのエラーを返します。

制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="ユーザーごとに完了ステータスでフィルター処理されるRunnerジョブ一覧の最大数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## ユーザープロジェクト用のRunnerジョブ一覧レートの制限 {#runner-job-list-rate-limits-for-user-projects}

{{< history >}}

- GitLab 19.6で`ci_rate_limit_rest_runner_job_list_project_filtered`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268997)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

ユーザーのプロジェクトにフィルター処理されたRunnerのジョブを一覧表示する繰り返しリクエストは、インスタンスに大きな負荷をかける可能性があります。これを防ぐために、各ユーザーが送信できるこれらのリクエストの数を制限できます。

このレート制限は、ユーザーのプロジェクトのジョブのみを一覧表示する[Runnerが処理したすべてのジョブを一覧表示する](../../api/runners.md#list-all-jobs-processed-by-a-runner)REST APIエンドポイントに適用されます。このエンドポイントは管理者モードの管理者や監査担当者にはRunnerのすべてのジョブを一覧表示するため、この制限は彼らには適用されません。

GitLabは次の制限を適用します:

- ユーザーごと: 設定可能で、デフォルトは1分あたり`330`件のリクエストです。

制限を`0`に設定すると、無効になります。制限を超えると、REST APIは`429 Too Many Requests`を返します。

制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="ユーザーあたりの、ユーザーのプロジェクトにフィルタリングしたランナージョブ一覧の最大数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## Runnerマネージャー一覧レートの制限 {#runner-manager-list-rate-limits}

{{< history >}}

- GitLab 19.6で`ci_rate_limit_rest_runner_manager_list`という名前の[機能フラグを使用して](../feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/269229)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

Runnerマネージャーを一覧表示する繰り返しリクエストは、インスタンスに大きな負荷をかける可能性があります。これを防ぐために、各ユーザーが一覧表示できるRunnerマネージャーの数を制限できます。

このレート制限は、[すべてのRunnerマネージャーを一覧表示する](../../api/runners.md#list-all-runners-managers)REST APIエンドポイントに適用されます。各リクエストは、Runnerマネージャーを制限にカウントします。残りの制限よりも多くのマネージャーを持つRunnerに対するリクエストは拒否され、拒否されたリクエストも制限にカウントされます。

GitLabは次の制限を適用します:

- ユーザーごと: 設定可能で、デフォルトは1分あたり`300000`件のRunnerマネージャーです。

制限を`0`に設定すると、無効になります。制限を超えると、REST APIは`429 Too Many Requests`を返します。

制限を設定するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="1ユーザーが一覧表示できる最大Runnerマネージャー数" >}}の値を設定します。
1. {{< ui text="変更を保存" >}}を選択します。

## アーティファクトの最大サイズ {#maximum-artifacts-size}

ジョブアーティファクトのサイズ制限を設定して、ストレージの使用量を制限します。ジョブ内の各アーティファクトファイルのデフォルトの最大サイズは100 MBです。

`artifacts:reports`で定義されたジョブアーティファクトには、[異なる制限](#maximum-file-size-per-type-of-artifact)が適用される場合があります。異なる制限が適用される場合、小さい方の値が使用されます。

> [!note]
> この設定は最終アーカイブファイルのサイズに適用され、ジョブ内の個別のファイルには適用されません。

次のアイテムに対してアーティファクトのサイズ制限を設定できます。

- インスタンス: すべてのプロジェクトとグループに適用される基本設定です。
- グループ: グループ内のすべてのプロジェクトのインスタンス設定をオーバーライドします。
- プロジェクト: 特定のプロジェクトのインスタンスとグループの両方の設定をオーバーライドします。

GitLab.comの制限については、[アーティファクトの最大サイズ](../../user/gitlab_com/_index.md#cicd)を参照してください。

インスタンスのアーティファクトの最大サイズを変更するには、次の手順に従います。

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="アーティファクトサイズの上限 (MB)" >}}テキストボックスに値を入力します。
1. {{< ui text="変更を保存" >}}を選択します。

## 最大インクルード数 {#maximum-number-of-includes}

[`include`キーワード](../../ci/yaml/includes.md)を使用してパイプラインにインクルードできる外部YAMLファイルの数を制限します。この制限により、パイプラインにインクルードされるファイルが多すぎる場合のパフォーマンスの問題を防ぐことができます。

デフォルトでは、パイプラインには最大150ファイルをインクルードできます。パイプラインでこの制限を超えると、エラーが発生して失敗します。

パイプラインあたりのインクルードできるファイルの最大数を設定するには、次の手順に従います。

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="最大インクルード" >}}テキストボックスに値を入力します。
1. {{< ui text="変更を保存" >}}を選択します。

## CIアーティファクトアーカイブの最大サイズ {#maximum-size-of-the-ci-artifacts-archive}

この設定は、[動的な子パイプライン](../../ci/pipelines/downstream_pipelines.md#dynamic-child-pipelines)のYAMLサイズを制限します。

CIアーティファクトアーカイブのデフォルトの最大サイズは5メガバイトです。

管理者エリアでこの制限を変更するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="動的な子パイプラインのアーティファクトの最大サイズ(バイト)" >}}テキストボックスに値を入力します。
1. {{< ui text="変更を保存" >}}を選択します。

[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)を使用してこの制限を変更するには、`max_artifacts_content_include_size`を新しい値で更新します。たとえば、20 MBに設定するには、次のコマンドを実行します。

```ruby
ApplicationSetting.update(max_artifacts_content_include_size: 20.megabytes)
```

## ジョブごとの最大キャッシュ数 {#maximum-number-of-caches-per-job}

{{< history >}}

- GitLab 18.10.8、18.11.5、19.0.2、および19.1で[ベータ](../../policy/development_stages_support.md#beta)版として[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/237685)されました。
- GitLab 19.2で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/242691)になりました。

{{< /history >}}

単一のCI/CDジョブが定義できる[`cache`](../../ci/yaml/_index.md#cache)キャッシュエントリの数を制限します。この制限は、キャッシュが`cache:key:files`を使用する場合に、パイプライン作成中にジョブがトリガーすることができるGitaly呼び出しの数に上限を設定します。

デフォルトでは、ジョブは最大4つのキャッシュを定義できます。ジョブがこの制限を超えると、設定はエラーで解析に失敗します。

値は1以上である必要があります。制限をデフォルトより高くすると、パイプライン作成パフォーマンスに影響を与える可能性があります。

ジョブごとの最大キャッシュ数を変更するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="CI/CD" >}}を選択します。
1. {{< ui text="継続的インテグレーションとデプロイ" >}}を展開します。
1. {{< ui text="ジョブごとの最大キャッシュ" >}}テキストボックスに値を入力します。
1. {{< ui text="変更を保存" >}}を選択します。

## CI/CD制限のインスタンス設定 {#cicd-limits-instance-configuration}

{{< details >}}

- 提供形態: GitLab Self-Managed

{{< /details >}}

一部のCI/CD制限は、インスタンス設定を編集することによってのみ変更できます。

前提条件: 

- そのインスタンスの[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)にアクセスできる必要があります。

### パイプライン内のデプロイジョブの最大数 {#maximum-number-of-deployment-jobs-in-a-pipeline}

パイプライン内のデプロイジョブの最大数を制限できます。デプロイとは、[`environment`](../../ci/environments/_index.md)が指定されたジョブのことです。パイプライン内のデプロイ数は、パイプラインの作成時にチェックされます。デプロイが多すぎるパイプラインは、`deployments_limit_exceeded`エラーで失敗します。

制限を変更するには、次の[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)コマンドで`default`プランの制限を変更します:

```ruby
Plan.default.actual_limits.update!(ci_pipeline_deployments: 500)
```

デフォルトの制限は`500`です。制限を`0`に設定すると、無効になります。

### パイプライントリガー数を制限する {#limit-the-number-of-pipeline-triggers}

プロジェクトごとにパイプライントリガーの最大数を制限できます。この制限は、新しいトリガーが作成されるたびにチェックされます。

新しいトリガーによってパイプライントリガーの総数が制限を超える場合、そのトリガーは無効と見なされます。

制限を`0`に設定すると、無効になります。デフォルトは`25000`です。

この制限を`100`に設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で以下を実行します:

```ruby
Plan.default.actual_limits.update!(pipeline_triggers: 100)
```

### 1日にパイプラインスケジュールによって作成できるパイプラインの数を制限する {#limit-the-number-of-pipelines-created-by-a-pipeline-schedule-each-day}

個々のパイプラインスケジュールが1日にトリガーできるパイプライン数を制限できます。

制限を超えてパイプラインを実行しようとするスケジュールは、最大実行頻度まで抑制されます。この頻度は、1,440（1日の分数）を制限値で割ることで計算されます。最大頻度ごとの例を示します。

- 1分に1回の場合、制限値は`1440`になります。
- 10分に1回の場合、制限値は`144`になります。
- 60分に1回の場合、制限値は`24`になります。

最小値は`24`、つまり60分に1回のパイプライン実行です。最大値の制限はありません。

GitLab Self-Managedインスタンスでこの制限を`1440`に設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で次のコマンドを実行します。

```ruby
Plan.default.actual_limits.update!(ci_daily_pipeline_schedule_triggers: 1440)
```

### スケジュールされたパイプラインの最大頻度 {#maximum-scheduled-pipeline-frequency}

[スケジュールされたパイプライン](../../ci/pipelines/schedules.md)は任意の[cron値](../../topics/cron/_index.md)で設定できますが、スケジュールされた時刻に常に正確に実行されるわけではありません。「パイプラインスケジュールワーカー」と呼ばれる内部プロセスが、すべてのスケジュールされたパイプラインをキューに入れますが、継続的に実行されるわけではありません。ワーカーは独自のスケジュールで実行され、開始準備ができたスケジュールされたパイプラインは、ワーカーが次に実行されるときにのみキューに入れられます。スケジュールされたパイプラインは、ワーカーよりも頻繁に実行することはできません。

パイプラインスケジュールワーカーのデフォルト頻度は`3-59/10 * * * *`（`0:03`、`0:13`、`0:23`などから始まる10分ごと）です。GitLab.comのデフォルト頻度は、[GitLab.comの設定](../../user/gitlab_com/_index.md#cicd)に記載されています。

パイプラインスケジュールワーカーの頻度を変更するには:

1. インスタンスの`gitlab.rb`ファイルで`gitlab_rails['pipeline_schedule_worker_cron']`の値を編集します。
1. 変更を反映するために[GitLabを再設定](../restart_gitlab.md#reconfigure-a-linux-package-installation)します。

例えば、パイプラインの最大頻度を1日2回に設定するには、`pipeline_schedule_worker_cron`を`0 */12 * * *`（毎日`00:00`と`12:00`）のcron値に設定します。

多数のパイプラインスケジュールが同時に実行されると、追加の遅延が発生する可能性があります。パイプラインスケジュールワーカーは、システム負荷を分散するために、各[バッチ](https://gitlab.com/gitlab-org/gitlab/-/blob/3426be1b93852c5358240c5df40970c0ddfbdb2a/app/workers/pipeline_schedule_worker.rb#L13-14)間にわずかな遅延を置いてパイプラインを処理します。これにより、システム負荷によっては、パイプラインスケジュールが予定時刻から数分から1時間以上遅れて開始される可能性があります。

### セキュリティポリシープロジェクトに定義できるスケジュールルールの数を制限する {#limit-the-number-of-schedule-rules-defined-for-security-policy-project}

セキュリティポリシープロジェクトごとに、スケジュールルールの総数を制限できます。この制限は、スケジュールルールを含むポリシーが更新されるたびにチェックされます。新しいスケジュールルールによってスケジュールルールの総数が制限を超える場合、新しいスケジュールルールは処理されません。

デフォルトでは、GitLabは処理可能なスケジュールルールの数を制限しません。

この制限を設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で以下を実行します:

```ruby
Plan.default.actual_limits.update!(security_policy_scan_execution_schedules: 100)
```

### グループおよびプロジェクトのCI/CD変数の制限 {#group-and-project-cicd-variable-limits}

グループおよびプロジェクトで定義できる[CI/CD変数](../../ci/variables/_index.md)の数は、インスタンス全体で制限されています。これらの制限は、新しい変数が作成されるたびにチェックされます。新しい変数によって変数の総数がそれぞれの制限を超える場合、新しい変数は作成されません。

各変数値のサイズは個別に制限されています。これらのサイズ制限は、あらゆる種類のCI/CD変数で共有され、[CI/CD変数の値を制限する](#limit-cicd-variable-values)の下で設定されます。グループおよびプロジェクトの変数については、GitLabは変数の値またはタイプが変更されるたびにチェックします。保存されている値がすでに制限を超えている変数は、誰かがそれを変更するまで引き続き機能します。

これらの制限のいずれかの`default`プランを更新するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で次のコマンドを実行します:

- [グループレベルのCI/CD変数](../../ci/variables/_index.md#for-a-group)制限（グループごと、デフォルト: `30000`）:

  ```ruby
  Plan.default.actual_limits.update!(group_ci_variables: 40000)
  ```

- [プロジェクトレベルのCI/CD変数](../../ci/variables/_index.md#for-a-project)制限（プロジェクトごと、デフォルト: `8000`）:

  ```ruby
  Plan.default.actual_limits.update!(project_ci_variables: 10000)
  ```

### アーティファクトのタイプごとの最大ファイルサイズ {#maximum-file-size-per-type-of-artifact}

{{< history >}}

- `ci_max_artifact_size_jacoco`の制限は、GitLab 17.3で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/159696)されました。
- GitLab 17.8で`ci_max_artifact_size_lsif`制限が[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/175684)されました。

{{< /history >}}

[`artifacts:reports`](../../ci/yaml/_index.md#artifactsreports)で定義されたジョブアーティファクトについて、Runnerによってアップロードされたファイルが最大ファイルサイズ制限を超える場合、そのファイルは拒否されます。この制限は、プロジェクトの[最大アーティファクトサイズ設定](#maximum-artifacts-size)と、指定されたアーティファクトタイプに対するインスタンスの制限を比較し、小さい方の値が適用されます。

制限はメガバイト単位で設定されるため、定義できる最小値は`1 MB`です。

アーティファクトのタイプごとにサイズ制限を設定できます。デフォルトが`0`の場合、その特定のアーティファクトタイプには制限がなく、プロジェクトの最大アーティファクトサイズ設定が使用されます。

| アーティファクト制限名                         | デフォルト値 |
|---------------------------------------------|---------------|
| `ci_max_artifact_size_accessibility`        | 0             |
| `ci_max_artifact_size_annotations`          | 0             |
| `ci_max_artifact_size_api_fuzzing`          | 0             |
| `ci_max_artifact_size_archive`              | 0             |
| `ci_max_artifact_size_browser_performance`  | 0             |
| `ci_max_artifact_size_cluster_applications` | 0             |
| `ci_max_artifact_size_cobertura`            | 0             |
| `ci_max_artifact_size_codequality`          | 0             |
| `ci_max_artifact_size_container_scanning`   | 0             |
| `ci_max_artifact_size_coverage_fuzzing`     | 0             |
| `ci_max_artifact_size_dast`                 | 0             |
| `ci_max_artifact_size_dependency_scanning`  | 0             |
| `ci_max_artifact_size_dotenv`               | 0             |
| `ci_max_artifact_size_jacoco`               | 0             |
| `ci_max_artifact_size_junit`                | 0             |
| `ci_max_artifact_size_license_management`   | 0             |
| `ci_max_artifact_size_license_scanning`     | 0             |
| `ci_max_artifact_size_load_performance`     | 0             |
| `ci_max_artifact_size_lsif`                 | 200 MB        |
| `ci_max_artifact_size_metadata`             | 0             |
| `ci_max_artifact_size_metrics_referee`      | 0             |
| `ci_max_artifact_size_metrics`              | 0             |
| `ci_max_artifact_size_network_referee`      | 0             |
| `ci_max_artifact_size_performance`          | 0             |
| `ci_max_artifact_size_requirements`         | 0             |
| `ci_max_artifact_size_requirements_v2`      | 0             |
| `ci_max_artifact_size_sarif`                | 10 MB         |
| `ci_max_artifact_size_sast`                 | 0             |
| `ci_max_artifact_size_secret_detection`     | 0             |
| `ci_max_artifact_size_terraform`            | 5 MB          |
| `ci_max_artifact_size_trace`                | 0             |
| `ci_max_artifact_size_cyclonedx`            | 1 MB          |

たとえば、`ci_max_artifact_size_junit`制限をGitLab Self-Managedで10 MBに設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で次のコマンドを実行します。

```ruby
Plan.default.actual_limits.update!(ci_max_artifact_size_junit: 10)
```

{{< ui text="管理者" >}}エリアで`ci_max_artifact_size_cyclonedx`を設定することもできます。詳細については、[CycloneDXアーティファクトサイズを制限する](#limit-cyclonedx-artifact-size)を参照してください。

### ジョブログの最大ファイルサイズ {#maximum-file-size-for-job-logs}

GitLabのジョブログファイルサイズの制限は、デフォルトで100 MBです。制限を超過したジョブは失敗とマークされ、Runnerによって破棄されます。

この制限は[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で変更できます。`ci_jobs_trace_size_limit`に、新しい値をメガバイト単位で設定します。

```ruby
Plan.default.actual_limits.update!(ci_jobs_trace_size_limit: 125)
```

GitLab Runnerには、Runner内の最大ログサイズを指定する[`output_limit`という設定](https://docs.gitlab.com/runner/configuration/advanced-configuration/#the-runners-section)もあります。Runnerの制限を超えたジョブは引き続き実行されますが、ログは制限に達すると切り詰められます。

### プロジェクトごとのアクティブなDASTプロファイルスケジュールの最大数 {#maximum-number-of-active-dast-profile-schedules-per-project}

プロジェクトごとのアクティブなDASTプロファイルスケジュールの数を制限できます。DASTプロファイルスケジュールは、アクティブまたは非アクティブにすることができます。

この制限は[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で変更できます。`dast_profile_schedules`に新しい値を設定します。

```ruby
Plan.default.actual_limits.update!(dast_profile_schedules: 50)
```

### CI/CD設定YAMLファイルの最大サイズと最大深度 {#maximum-size-and-depth-of-cicd-configuration-yaml-files}

{{< history >}}

- GitLab 17.3で`max_yaml_size_bytes`のデフォルト値が[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/160826)されました。

{{< /history >}}

単一のCI/CD設定YAMLファイルに対するデフォルトの最大サイズは2メガバイトで、デフォルトの最大深度は100です。

これらの制限は、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で変更できます。

- YAMLの最大サイズを更新するには、`max_yaml_size_bytes`に新しい値をメガバイト単位で設定します。

  ```ruby
  ApplicationSetting.update(max_yaml_size_bytes: 4.megabytes)
  ```

  `max_yaml_size_bytes`の値はYAMLファイルのサイズに直接関係するのではなく、関連オブジェクトに割り当てられるメモリに関係します。

- YAMLの最大深度を更新するには、`max_yaml_depth`に行数単位で新しい値を設定します。

  ```ruby
  ApplicationSetting.update(max_yaml_depth: 125)
  ```

### CI/CD設定全体の最大サイズ {#maximum-size-of-the-entire-cicd-configuration}

{{< history >}}

- GitLab 17.3で`max_yaml_size_bytes`のデフォルト値が[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/160826)されました。
- GitLab 17.3で`ci_max_total_yaml_size_bytes`のデフォルト値が[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/160826)されました。

{{< /history >}}

すべてのYAML設定ファイルを含む、パイプライン設定全体に対して割り当て可能な最大メモリ量（バイト単位）です。

デフォルト値は、[`max_yaml_size_bytes`](#maximum-size-and-depth-of-cicd-configuration-yaml-files)（デフォルトは2 MB）と[`ci_max_includes`](../../api/settings.md#available-settings)（デフォルトは150）を乗算することで算出されます。

- GitLab 17.2以前: 1 MB × 150 = `157286400`バイト（150 MB）。
- GitLab 17.3以降: 2 MB × 150 = `314572800`バイト（314.6 MB）。

この制限を変更するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)を使用します。CI/CD設定に割り当て可能な最大メモリ量を更新するには、`ci_max_total_yaml_size_bytes`に新しい値を設定します。たとえば、20 MBに設定するには、次のコマンドを実行します。

```ruby
ApplicationSetting.update(ci_max_total_yaml_size_bytes: 20.megabytes)
```

この制限は、パイプラインが作成されたときに、単一のCI/CDジョブ用に保存されるコンパイル済み設定も制限します。単一のジョブの設定は、常にパイプライン全体の設定のサブセットであるため、この制限を超えることはできません。

### CI/CDジョブのアノテーション数を制限する {#limit-cicd-job-annotations}

CI/CDジョブごとの[アノテーション](../../ci/yaml/artifacts_reports.md#artifactsreportsannotations)の最大数に制限を設定できます。

制限を`0`に設定すると、無効になります。デフォルトは`20`です。

インスタンスでこの制限を`100`に設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で次のコマンドを実行します。

```ruby
Plan.default.actual_limits.update!(ci_job_annotations_num: 100)
```

### CI/CDジョブのアノテーションファイルサイズを制限する {#limit-cicd-job-annotations-file-size}

CI/CDジョブの[アノテーション](../../ci/yaml/artifacts_reports.md#artifactsreportsannotations)の最大サイズに制限を設定できます。

制限を`0`に設定すると、無効になります。デフォルトは80 KBです。

この制限を100 KBに設定するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)で以下を実行します:

```ruby
Plan.default.actual_limits.update!(ci_job_annotations_size: 100.kilobytes)
```

### CI/CDテーブルの最大データベースパーティションサイズ {#maximum-database-partition-size-for-cicd-tables}

{{< history >}}

- GitLab 18.0で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/189131)されました。
- GitLab 18.11で[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/577314)されました。

{{< /history >}}

パーティション分割テーブルのパーティションが使用できる最大ディスク容量（バイト単位）。これを超えると新しいパーティションが自動的に作成されます。デフォルトは100 GBです。

この制限を変更するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)を使用します。この制限を変更するには、`ci_partitions_size_limit`を新しい値で更新します。たとえば、20 GBに設定するには、次のコマンドを実行します。

```ruby
ApplicationSetting.update(ci_partitions_size_limit: 20.gigabytes)
```

### CI/CDパーティションの最大時間枠 {#maximum-time-window-for-cicd-partitions}

{{< history >}}

- GitLab 18.10で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/577314)されました。

{{< /history >}}

新しいCIパーティションが作成され、システムが次のパーティションセットに切り替わるまでの時間枠（秒単位）。1か月から6か月の間にする必要があります。デフォルトは1か月（2592000秒）です。

この制限を変更するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)を使用します。この制限を変更するには、`ci_partitions_in_seconds_limit`を新しい値で更新します。例えば、3か月に設定するには:

```ruby
ApplicationSetting.update(ci_partitions_in_seconds_limit: ChronicDuration.parse('3 months'))
```

### 自動パイプラインクリーンアップの最大保持期間 {#maximum-retention-period-for-automatic-pipeline-cleanup}

{{< history >}}

- GitLab 18.0で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/189191)されました。

{{< /history >}}

[自動パイプラインクリーンアップ](../../ci/pipelines/settings.md#automatic-pipeline-cleanup)の上限を設定します。デフォルトは1年です。

この制限を変更するには、[GitLab Railsコンソール](../operations/rails_console.md#starting-a-rails-console-session)を使用します。この制限を変更するには、`ci_delete_pipelines_in_seconds_limit_human_readable`を新しい値で更新します。たとえば3年に設定するには、次のコマンドを実行します。

```ruby
ApplicationSetting.update(ci_delete_pipelines_in_seconds_limit_human_readable: '3 years')
```
