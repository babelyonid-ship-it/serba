---
stage: Verify
group: Pipeline Execution
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
gitlab_dedicated: yes
title: CI/CDの設定
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

管理者エリアでGitLabインスタンスのCI/CDを設定します。

前提条件: 

- 管理者アクセス権が必要です。

次の設定を使用できます:

- 変数: インスタンス内のすべてのプロジェクトで使用できるCI/CD変数を設定します。
- 継続的インテグレーションとデプロイ: Auto DevOps、ジョブ、アーティファクト、インスタンスRunner、パイプライン機能の設定を行います。
- パッケージレジストリ: パッケージ転送とファイルサイズの制限を設定します。
- Runner: Runnerの登録、バージョン管理、トークンの設定を行います。
- ジョブトークンの権限: プロジェクト間のジョブトークンによるアクセスを制御します。
- ジョブログ: 増分ログの生成などのジョブログの設定を行います。
- [CI/CDの制限](../cicd/limits.md)。

## 継続的インテグレーションとデプロイの設定にアクセスする {#access-continuous-integration-and-deployment-settings}

Auto DevOps、インスタンスRunner、ジョブアーティファクトなどのCI/CD設定をカスタマイズします。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **継続的インテグレーションとデプロイ**を展開します。

### すべてのプロジェクトでAuto DevOpsを設定する {#configure-auto-devops-for-all-projects}

`.gitlab-ci.yml`ファイルがないすべてのプロジェクトで[Auto DevOps](../../topics/autodevops/_index.md)が実行されるように設定します。この設定は、既存のプロジェクトと新しいプロジェクトの両方に適用されます。

インスタンス内のすべてのプロジェクトに対してAuto DevOpsを設定するには:

1. **すべてのプロジェクトでデフォルトのAuto DevOpsパイプライン**チェックボックスをオンにします。
1. オプション。Auto DeployとAuto Review Appsを使用するには、[Auto DevOpsベースドメイン](../../topics/autodevops/requirements.md#auto-devops-base-domain)を指定します。
1. **変更を保存**を選択します。

### インスタンスRunner {#instance-runners}

#### 新しいプロジェクトでインスタンスRunnerを有効にする {#enable-instance-runners-for-new-projects}

デフォルトで、すべての新しいプロジェクトでインスタンスRunnerを使用できるようにします。

新しいプロジェクトでインスタンスRunnerを使用できるようにするには:

1. **新しいプロジェクトでインスタンスのRunnerを有効にする**チェックボックスをオンにします。
1. **変更を保存**を選択します。

#### インスタンスRunnerの詳細を追加する {#add-details-for-instance-runners}

インスタンスRunnerに関する説明テキストを追加します。このテキストは、すべてのプロジェクトのRunner設定に表示されます。

インスタンスRunnerの詳細を追加するには:

1. **インスタンスRunnerの詳細**テキストボックスにテキストを入力します。Markdown形式を使用できます。
1. **変更を保存**を選択します。

レンダリングされた詳細を表示するには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトまたはグループを見つけます。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **Runner**を展開します。

![プロジェクトのRunner設定に、インスタンスRunnerのガイドラインに関するメッセージが表示されます。](img/continuous_integration_instance_runner_details_v17_6.png)

#### プロジェクトRunnerを複数のプロジェクトで共有する {#share-project-runners-with-multiple-projects}

プロジェクトRunnerを複数のプロジェクトで共有します。

前提条件: 

- 登録済みの[プロジェクトRunner](../../ci/runners/runners_scope.md#project-runners)が必要です。

プロジェクトRunnerを複数のプロジェクトで共有するには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**CI/CD** > **Runner**を選択します。
1. 編集するRunnerを選択します。
1. 右上隅で、**編集**（{{< icon name="pencil" >}}）を選択します。
1. **このRunnerのプロジェクトを制限する**で、プロジェクトを検索します。
1. プロジェクトの左側にある**有効**を選択します。
1. 追加の各プロジェクトに対して、このプロセスを繰り返します。

### ジョブアーティファクト {#job-artifacts}

[ジョブアーティファクト](../cicd/job_artifacts.md)がGitLabインスタンス全体でどのように保存および管理されるかを制御します。

#### アーティファクトのデフォルトの有効期限を設定する {#set-default-artifacts-expiration}

ジョブアーティファクトが自動的に削除されるまでの保持期間を設定します。デフォルトの有効期限は30日です。

期間を指定する構文は[`artifacts:expire_in`](../../ci/yaml/_index.md#artifactsexpire_in)に記載されています。プロジェクトの`.gitlab-ci.yml`ファイルでは、個々のジョブ定義でこのデフォルト値をオーバーライドできます。

この設定の変更は、新しいアーティファクトにのみ適用されます。既存のアーティファクトには、元の有効期限が維持されます。古いアーティファクトを手動で期限切れにする方法については、[トラブルシューティングのドキュメント](../cicd/job_artifacts_troubleshooting.md#delete-old-builds-and-artifacts)を参照してください。

ジョブアーティファクトのデフォルトの有効期限を設定するには:

1. **デフォルトのアーティファクトの有効期限**テキストボックスに値を入力します。
1. **変更を保存**を選択します。

#### 最後に成功したパイプラインのアーティファクトを保持する {#keep-artifacts-from-latest-successful-pipelines}

GitLabは、各Git ref（ブランチまたはタグ）について、以下のパイプラインのアーティファクトを保持します:

- そのrefの最新のパイプライン。失敗した場合や、手動ジョブによってブロックされている場合も含まれます。
- 直近の成功したパイプライン。最新のパイプラインと異なる場合に限ります。

デフォルトでは、これらのアーティファクトは有効期限に関係なく保持されます。

この設定は、[プロジェクトの設定](../../ci/jobs/job_artifacts.md#keep-artifacts-from-most-recent-successful-jobs)よりも優先されます。インスタンスでこの設定を無効にすると、個々のプロジェクトで有効にすることはできません。

この機能を無効にしても、すでに保持されているアーティファクトがすぐに期限切れになるわけではありません。これらのアーティファクトが期限切れになるには、そのブランチで新しいパイプラインが完了するか、手動ジョブによってブロックされる必要があります。

> [!note]
> すべてのアプリケーション設定には、[カスタマイズ可能なキャッシュ有効期限間隔](../application_settings_cache.md)があり、設定変更の影響を遅らせる可能性があります。

最新の成功したパイプラインのアーティファクトを保持するには:

1. **最新の成功したパイプライン内のすべてのジョブの、最新のアーティファクトを保持します**チェックボックスをオンにします。
1. **変更を保存**を選択します。

アーティファクトが設定された有効期限に従って期限切れになるようにするには、代わりにチェックボックスをオフにします。

#### 外部リダイレクト警告ページを表示または非表示にする {#display-or-hide-the-external-redirect-warning-page}

ユーザーがGitLab Pagesでジョブアーティファクトを表示するときに、警告ページを表示するかどうかを制御します。この警告は、ユーザーが生成したコンテンツの潜在的なセキュリティリスクについて注意を促します。

外部リダイレクト警告ページは、デフォルトで表示されます。非表示にするには:

1. **ジョブアーティファクトの外部リダイレクトページを有効にする**チェックボックスをオフにします。
1. **変更を保存**を選択します。

### パイプライン {#pipelines}

#### パイプラインをアーカイブする {#archive-pipelines}

指定した期間が経過した古いパイプラインと、そのすべてのジョブを自動的にアーカイブします。アーカイブされたジョブは、次のようになります:

- ジョブログの上部に、**このジョブはアーカイブされています**という通知が表示されます。
- 再実行や再試行はできません。
- 環境が自動停止する際に、[on-stopデプロイアクション](../../ci/environments/_index.md#stopping-an-environment)として実行することはできません。
- ジョブログは引き続き表示されます。

アーカイブまでの期間は、パイプラインが作成された時点から測定されます。期間は1日以上にする必要があります。有効な期間の例として、`15 days`、`1 month`、`2 years`などがあります。パイプラインを自動的にアーカイブしない場合は、このフィールドを空のままにします。

GitLab.comについては、[パイプラインアーカイブ](../../user/gitlab_com/_index.md#cicd)を参照してください。

ジョブのアーカイブを設定するには:

1. **パイプラインをアーカイブ**テキストボックスに値を入力します。
1. **変更を保存**を選択します。

#### デフォルトでパイプライン変数を許可する {#allow-pipeline-variables-by-default}

{{< history >}}

- GitLab 18.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/190833)されました。

{{< /history >}}

新しいグループ内の新しいプロジェクトで、デフォルトでパイプライン変数を許可するかどうかを制御します。

無効にすると、[パイプライン変数を使えるデフォルトロール](../../user/group/access_and_permissions.md#set-the-default-role-that-can-use-pipeline-variables)設定が、新しいグループでは**誰にも許可しない**になり、その設定が新しいグループ内の新しいプロジェクトにも引き継がれます。有効にすると、代わりに**デベロッパー**がデフォルトになります。

> [!warning]
> 新しいグループとプロジェクトで最も安全なデフォルトを維持するために、この設定を無効にすることをお勧めします。

新しいグループ内のすべての新しいプロジェクトで、デフォルトでパイプライン変数を許可するには:

1. **新しいグループでデフォルトでパイプライン変数を許可する**チェックボックスをオンにします。
1. **変更を保存**を選択します。

グループまたはプロジェクトの作成後に、メンテナーは別の設定を選択できます。

#### デフォルトでCI/CD変数を保護する {#protect-cicd-variables-by-default}

プロジェクトとグループで新しく作成されるすべてのCI/CD変数を、デフォルトで保護するように設定します。保護された変数は、保護ブランチまたは保護タグで実行されるパイプラインでのみ使用できます。

すべての新しいCI/CD変数をデフォルトで保護するには:

1. **デフォルトで保護されるCI/CD変数**チェックボックスをオンにします。
1. **変更を保存**を選択します。

#### デフォルトのCI/CD設定ファイルを指定する {#specify-a-default-cicd-configuration-file}

すべての新しいプロジェクトで、CI/CD設定ファイルのデフォルトとして使用するカスタムパスとファイル名を設定します。デフォルトでは、GitLabはプロジェクトのルートディレクトリにある`.gitlab-ci.yml`ファイルを使用します。

この設定は、変更後に作成された新しいプロジェクトにのみ適用されます。既存のプロジェクトでは、現在のCI/CD設定ファイルパスを引き続き使用します。

カスタムのデフォルトCI/CD設定ファイルのパスを設定するには:

1. **デフォルトのCI/CD設定ファイル**テキストボックスに値を入力します。
1. **変更を保存**を選択します。

個々のプロジェクトで、このインスタンスのデフォルトをオーバーライドするには、[カスタムCI/CD設定ファイルを指定](../../ci/pipelines/settings.md#specify-a-custom-cicd-configuration-file)します。

#### Jenkins移行バナーを表示または非表示にする {#display-or-hide-the-jenkins-migration-banner}

{{< history >}}

- GitLab 17.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/470025)されました。

{{< /history >}}

JenkinsからGitLab CI/CDへの移行を推奨するバナーを表示するかどうかを制御します。このバナーは、[Jenkinsインテグレーションが有効になっている](../../integration/jenkins.md)プロジェクトのマージリクエストに表示されます。

![JenkinsからGitLab CIへの移行を促すバナー](img/suggest_migrate_from_jenkins_v17_7.png)

Jenkins移行バナーはデフォルトで表示されます。非表示にするには:

1. **「Jenkinsからの移行」バナーを表示する**チェックボックスをオンにします。
1. **変更を保存**を選択します。

## パッケージレジストリ設定にアクセスする {#access-package-registry-settings}

NuGetパッケージの検証、Helmパッケージの制限、パッケージファイルサイズの制限、パッケージ転送を設定します。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **パッケージレジストリ**を展開します。

### NuGetパッケージのメタデータURLの検証をスキップする {#skip-nuget-package-metadata-url-validation}

NuGetパッケージの`projectUrl`、`iconUrl`、`licenseUrl`メタデータの検証をスキップします。

デフォルトでは、GitLabはこれらのURLを検証します。GitLabインスタンスがインターネットにアクセスできない場合、この検証は失敗し、NuGetパッケージをアップロードできません。

NuGetパッケージのメタデータURLの検証をスキップするには:

1. **NuGetパッケージのメタデータURLの検証をスキップ**チェックボックスをオンにします。
1. **変更を保存**を選択します。

### チャンネルごとのHelmパッケージの最大数を設定する {#set-maximum-helm-packages-per-channel}

チャンネルごとに一覧表示できるHelmパッケージの最大数を設定します。

Helmパッケージの制限を設定するには:

1. **パッケージ制限**で、**チャネルごとのHelmパッケージの最大数**フィールドに値を入力します。
1. **変更を保存**を選択します。

### パッケージファイルサイズの制限を設定する {#set-package-file-size-limits}

ストレージの使用量を制御し、システムのパフォーマンスを維持するために、パッケージの種類ごとにファイルの最大サイズ制限を設定します。

次のパッケージの最大ファイルサイズ制限（バイト単位）を設定できます:

- Conanパッケージ
- Helmチャート
- Mavenパッケージ
- npmパッケージ
- NuGetパッケージ
- PyPIパッケージ
- Terraformモジュールパッケージ
- 汎用パッケージ

パッケージファイルサイズの制限を設定するには:

1. **パッケージファイルサイズの制限**で、設定する制限の値を入力します。
1. **サイズ制限を保存**を選択します。

### パッケージ転送を制御する {#control-package-forwarding}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

パッケージがGitLabパッケージレジストリで見つからない場合に、パッケージリクエストをパブリックレジストリに転送するかどうかを制御します。

デフォルトでは、GitLabはパッケージリクエストをそれぞれのパブリックレジストリに転送します:

- Mavenリクエストは[Maven Central](https://search.maven.org/)に転送されます。
- npmリクエストは[npmjs.com](https://www.npmjs.com/)に転送されます。
- PyPIリクエストは[pypi.org](https://pypi.org/)に転送されます。

パッケージ転送をオフにするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**概要** > **グループ**を選択し、お使いのグループを見つけます。
1. **設定** > **CI/CD**を選択します。
1. **パッケージレジストリ**を展開します。
1. 以下のチェックボックスのいずれかをオフにします:
   - **npmパッケージリクエストを転送します**
   - **PyPIパッケージリクエストを転送します**
1. **変更を保存**を選択します。

Mavenパッケージのリクエスト転送をオフにする方法については、[パッケージレジストリ内のMavenパッケージ](../../user/packages/maven_repository/_index.md#request-forwarding-to-maven-central)を参照してください。

## Runner設定にアクセスする {#access-runner-settings}

Runnerのバージョン管理と登録の設定を行います。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **Runner**を展開します。

### Runnerのバージョン管理を制御する {#control-runner-version-management}

インスタンスが[Runnerのアップグレードが必要かどうかを判断する](../../ci/runners/runners_scope.md#determine-which-runners-need-to-be-upgraded)ために、GitLab.comから公式のRunnerバージョンデータをフェッチするかどうかを制御します。

デフォルトでは、GitLabはRunnerバージョンデータをフェッチします。このデータのフェッチを停止するには:

1. **Runnerのバージョン管理**で、**GitLab.comからGitLab Runnerのリリースバージョンデータを取得する**チェックボックスをオフにします。
1. **変更を保存**を選択します。

### Runner登録を制御する {#control-runner-registration}

Runnerを登録できるユーザーと、登録トークンの使用を許可するかどうかを制御します。

> [!warning]
> Runnerの登録トークンを渡し、特定の設定引数をサポートするオプションは、レガシーと見なされ、推奨されません。[Runner作成ワークフロー](https://docs.gitlab.com/runner/register/#register-with-a-runner-authentication-token)を使用して認証トークンを生成し、Runnerを登録してください。このプロセスにより、Runnerの所有権を完全に追跡できるようになり、Runnerフリートのセキュリティが強化されます。
>
> 詳細については、[新しいRunner登録ワークフローに移行する](../../ci/runners/new_creation_workflow.md)を参照してください。

デフォルトでは、Runner登録トークンの使用と、プロジェクトメンバーおよびグループメンバーによるRunnerの登録が許可されています。Runnerの登録を制限するには:

1. **Runnerの登録**で次のいずれかのチェックボックスをオフにします:
   - **Runner登録トークンを許可**
   - **プロジェクトのメンバーはRunnerを作成できます**
   - **グループのメンバーはRunnerを作成できます**
1. **変更を保存**を選択します。

> [!note]
> プロジェクトメンバーのRunner登録を無効にすると、登録トークンは自動的にローテーションします。以前のトークンは無効になるため、プロジェクトの新しい登録トークンを使用する必要があります。

### 特定のグループに対してRunnerの登録を制限する {#restrict-runner-registration-for-a-specific-group}

特定のグループのメンバーがRunnerを登録できるかどうかを制御します。

前提条件: 

- [Runnerの登録設定](#control-runner-registration)で**グループのメンバーはRunnerを作成できます**チェックボックスがオンになっている必要があります。

特定のグループに対してRunnerの登録を制限するには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**概要** > **グループ**を選択して、グループを見つけます。
1. **編集**を選択します。
1. **Runnerの登録**で、**新しいグループRunnerを登録できます**チェックボックスをオフにします。
1. **変更を保存**を選択します。

## ジョブトークン権限設定にアクセスする {#access-job-token-permission-settings}

CI/CDジョブトークンによるプロジェクトへのアクセス方法を制御します。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **ジョブトークンの権限**を展開します。

### ジョブトークン許可リストを強制する {#enforce-job-token-allowlist}

{{< history >}}

- GitLab 17.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/496647)されました。

{{< /history >}}

すべてのプロジェクトで、許可リストを使用してジョブトークンアクセスを制御することを必須にします。

この設定を有効にすると、次のようになります:

- CI/CDジョブトークンは、トークンの発行元プロジェクトが許可リストに追加されている場合にのみ、プロジェクトにアクセスできます。
- ユーザーが許可リストを無効にしようとすると、[CI/CDジョブトークンスコープAPI](../../api/project_job_token_scopes.md#update-the-cicd-job-token-access-settings-for-a-project)がエラーを返します。

詳細については、[プロジェクトへのジョブトークンアクセスを制御する](../../ci/jobs/ci_job_token.md#control-job-token-access-to-your-project)を参照してください。

ジョブトークン許可リストを強制するには:

1. **認証されたグループとプロジェクト**で、**全プロジェクトでジョブトークンの許可リストを有効にして適用する**チェックボックスをオンにします。
1. **変更を保存**を選択します。

## 再利用されたプロジェクトパスに対するJWT制限 {#jwt-restriction-for-reclaimed-project-paths}

{{< history >}}

- この制限は、GitLab 19.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/600358)されました。
- `block_jwt_for_reclaimed_paths`アプリケーション設定は、GitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/623356)されました。

{{< /history >}}

GitLabは、以前に使用されていたネームスペースパスに名前変更または移動されたプロジェクトのCI/CDパイプラインで、JWTおよびOIDCトークンの生成をブロックします。この制限により、ネームスペース再取得による認証バイパス攻撃を防止します。

移動または名前変更されたプロジェクトでCI/CDパイプラインがブロックされる場合、管理者はこの制限を無効にできます。ただし、これにはセキュリティリスクが伴います。

> [!warning]
> この制限を無効にすると、ネームスペース再取得による認証バイパス攻撃を防止するセキュリティ制御が解除されます。内部脅威のリスクを理解し、受け入れる場合にのみ、この設定を無効にしてください。この制限はデフォルトで有効になっており、ほとんどのインスタンスで有効のままにしておく必要があります。

再利用されたパスに対するJWT制限を無効にするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **継続的インテグレーションとデプロイ**を展開します。
1. **再取得したプロジェクトパスでのJWT生成をブロック**チェックボックスをオフにします。
1. **変更を保存**を選択します。

この制限が有効になっている場合、CI/CDジョブでトークンの生成に失敗し、次のエラーが表示されます:

- ``ID token issuance is disabled in CI because a project path in the `sub` claim was previously used by a different project.``

## ジョブログ設定にアクセスする {#access-job-log-settings}

CI/CDジョブログの保存、処理、更新の方法を制御します。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **ジョブログ**を展開します。

### ジョブログの更新頻度を設定する {#configure-the-frequency-of-job-log-updates}

{{< history >}}

- GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/565373)されました。

{{< /history >}}

ジョブの実行中にジョブログの更新を送信する頻度を設定します。更新間隔を短くするとジョブログがより早く表示されますが、トレースの更新リクエスト数が増加します。ジョブログを開いているときの更新間隔は、ジョブログを開いていないときの更新間隔以下にする必要があります。

ジョブログの更新間隔を設定するには:

1. **ジョブのログが更新される間隔**に値を入力します。
1. **ジョブのログ表示時の更新間隔**に値を入力します。
1. **変更を保存**を選択します。

### 増分ログの生成を設定する {#configure-incremental-logging}

{{< history >}}

- インスタンス設定はGitLab 17.11で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/186182)され、`ci_enable_live_trace` [機能フラグ](../feature_flags/_index.md)を置き換えます。
- `ci_enable_live_trace` GitLab 18.0で[削除](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/189232)されました。

{{< /history >}}

Redisを使用してジョブログを一時的にキャッシュし、アーカイブされたログをオブジェクトストレージに増分アップロードします。これにより、パフォーマンスが向上し、ディスク容量の使用量が削減されます。

詳細については、[増分ログの生成](../cicd/job_logs.md#incremental-logging)を参照してください。

前提条件: 

- CI/CDアーティファクト、ログ、およびビルド用に[オブジェクトストレージを設定](../cicd/job_artifacts.md#using-object-storage)する必要があります。

すべてのプロジェクトで増分ログの生成をオンにするには:

1. 右上隅で、**管理者**を選択します。
1. 左サイドバーで、**設定** > **CI/CD**を選択します。
1. **ジョブログ**セクションを展開します。
1. **増分ログ設定**で、**増分ログを有効にする**チェックボックスをオンにします。
1. **変更を保存**を選択します。

## CI/CDカタログの設定 {#cicd-catalog-settings}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/582044)されました。

{{< /history >}}

[CI/CDカタログ](../../ci/components/_index.md)にコンポーネントを公開できるプロジェクトを制御します。

これらの設定にアクセスするには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**設定** > **CI/CD**を選択します。
1. **カタログ**を展開します。

### CI/CDカタログへの公開を制限する {#restrict-cicd-catalog-publishing}

デフォルトでは、どのプロジェクトでもCI/CDカタログにコンポーネントを公開できます。許可リストを設定することで、公開できるプロジェクトを制限できます。

許可リストの状態に応じて、次のように動作します:

- 空の場合（デフォルト）: すべてのプロジェクトがカタログに公開できます。
- 任意の数のプロジェクトが入力されている場合: 許可リストのエントリに一致するプロジェクトのみが公開できます。

許可リストのエントリは次の形式で定義できます:

- 完全一致のプロジェクトパス。例: `my-group/my-project`。
- 正規表現: 例:
  - `my-group/.*`: グループ内のすべてのプロジェクト。
  - `my-group/security-.*`: 名前が`security-`で始まるプロジェクト。

CI/CDカタログ公開の許可リストを設定するには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**設定** > **CI/CD**を選択します。
1. **カタログ**を展開します。
1. **CI/CDカタログ公開の許可リスト**テキストエリアに、1行につき1つのパスパターンを入力します。
1. **変更を保存**を選択します。

許可リストに含まれていないプロジェクトがコンポーネントのバージョンを公開しようとすると、`not authorized to publish`エラーが返されます。

## 必須のパイプライン設定（非推奨） {#required-pipeline-configuration-deprecated}

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

{{< history >}}

- GitLab 17.0で[削除](https://gitlab.com/gitlab-org/gitlab/-/issues/389467)されました。
- GitLab 17.4で、無効をデフォルトとする`required_pipelines`という名前の[機能フラグを使用して](../feature_flags/_index.md)、[再度追加](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/165111)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!warning]
> この機能はGitLab 15.9で[非推奨](https://gitlab.com/gitlab-org/gitlab/-/issues/389467)になり、17.0で削除されました。17.4以降は、デフォルトで無効になっている機能フラグ`required_pipelines`を有効にした場合にのみ使用できます。代わりに、[コンプライアンスパイプライン](../../user/compliance/compliance_pipelines.md)を使用してください。これは破壊的な変更です。

GitLabインスタンスのすべてのプロジェクトに対して、CI/CDテンプレートを必須のパイプライン設定として指定できます。次のテンプレートを使用できます:

- デフォルトのCI/CDテンプレート
- [インスタンステンプレートリポジトリ](instance_template_repository.md)に保存されているカスタムテンプレート

  > [!note]
  > インスタンステンプレートリポジトリで定義された設定を使用する場合、ネストされた[`include:`](../../ci/yaml/_index.md#include)キーワード（`include:file`、`include:local`、`include:remote`、`include:template`を含む）は[機能しません](https://gitlab.com/gitlab-org/gitlab/-/issues/35345)。

パイプラインの実行時に、プロジェクトCI/CD設定は必須のパイプライン設定とマージされます。マージ後の設定は、必須のパイプライン設定で[`include`キーワード](../../ci/yaml/_index.md#include)を使用してプロジェクトの設定を追加した場合と同じになります。プロジェクトのマージ済み設定全体を表示するには、パイプラインエディタで[設定全体を表示](../../ci/pipeline_editor/_index.md#view-full-configuration)します。

必須のパイプライン設定のCI/CDテンプレートを選択するには:

1. 左側のサイドバーの下部で、**管理者**を選択します。
1. **設定** > **CI/CD**を選択します。
1. **必須のパイプライン設定**セクションを展開します。
1. ドロップダウンリストからCI/CDテンプレートを選択します。
1. **変更を保存**を選択します。
