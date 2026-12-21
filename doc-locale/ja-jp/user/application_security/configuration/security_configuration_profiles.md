---
stage: Security Governance
group: Security Controls
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: セキュリティ設定プロファイルを管理する
---

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.9で`security_scan_profiles_feature`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/groups/gitlab-org/-/work_items/19802)されました。デフォルトでは有効になっています。
- GitLab 18.10でシークレット検出プロファイルが[追加](https://gitlab.com/groups/gitlab-org/-/epics/19903)されました。
- GitLab 18.11でSASTプロファイルが[追加](https://gitlab.com/groups/gitlab-org/-/epics/19951)されました。
- GitLab 19.0で依存関係スキャンプロファイルが`security_scan_profiles_dependency_scanning`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/groups/gitlab-org/-/epics/19952)されました。デフォルトでは有効になっています。
- 機能フラグ`security_scan_profiles_dependency_scanning`はGitLab 19.1で[削除](https://gitlab.com/gitlab-org/gitlab/-/work_items/593778)されました。
- GitLab 19.4で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/250556)になりました。機能フラグ`security_scan_profiles_feature`は削除されました。

{{< /history >}}

セキュリティ設定プロファイルは、プロジェクト全体でセキュリティスキャナーをどのように、いつ実行するかを定義する集中化された設定です。セキュリティ設定プロファイルを使用して、組織全体のセキュリティスキャナーを効率的に管理します。プロファイルベースのアプローチにより、手動設定を最小限に抑えながらベストプラクティスを適用できます。レガシースキャナー設定では、YAMLファイルまたは個々のプロジェクト設定を編集する必要があります。プロファイルを使用すると、コードを変更することなく、同じスキャナー設定を複数のプロジェクトに一度に適用できます。

<i class="fa-youtube-play" aria-hidden="true"></i> 概要については、[セキュリティ設定プロファイルの紹介](https://www.youtube.com/watch?v=QbnLGzTEqGI)を参照してください。

プロファイルをグループに適用すると、GitLabはそのグループとサブグループ内の各プロジェクトにプロファイルを適用します。プロファイルはグループ自体には関連付けられないため、後でグループに追加したプロジェクトにはプロファイルが適用されません。

次の2種類のプロファイルを使用できます:

- [デフォルトプロファイル](#default-profiles): GitLabによって事前設定されています。これらを使用すると、最小限の設定で数分でセキュリティスキャンを有効にできます。
- [カスタムプロファイル](#custom-profiles): 独自のスキャントリガーとスキャナー設定を使用して、ユーザーが作成します。

## プロファイルの詳細を表示する {#view-profile-details}

プロファイルの設定を表示するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティ設定**を選択します。
1. **スキャナー**タブを選択します。
1. スキャナーの行で、**プロファイルの管理**を選択します。
1. プロファイルを選択します。

プロファイルの詳細には、説明、アナライザータイプ、スキャントリガー、および高度な設定が表示されます。

自動トリアージと修正のプロファイルの詳細を表示するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティ設定**を選択します。
1. **自動トリアージと修正**タブを選択します。少なくとも1つのプロジェクトにプロファイルが設定されている場合にのみ、タブにプロファイルが一覧表示されます。
1. プロファイルの隣にある**詳細を表示**を選択します。

各スキャナーがどのプロジェクトをカバーしているかを確認するには、セキュリティインベントリで[スキャナーカバレッジ](../security_inventory/_index.md#scanner-coverage)を表示します。

## プロファイルを適用する {#apply-profiles}

任意のデフォルトプロファイルまたはカスタムプロファイルをサブグループとプロジェクトに適用できます。

前提条件: 

- プロジェクトまたはグループのセキュリティマネージャー、メンテナー、またはオーナーロール、あるいは`apply_security_scan_profiles`権限を持つカスタムロール。

### UIでプロファイルを適用する {#apply-profiles-in-the-ui}

セキュリティインベントリを使用して、単一のプロジェクト、または複数のサブグループとプロジェクトに一度にプロファイルを適用できます。[トリアージと修正ウィザード](#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard)を使用して、自動トリアージと修正のプロファイルを適用することもできます。

{{< tabs >}}

{{< tab title="個々のプロジェクト" >}}

単一のプロジェクトでセキュリティスキャナーを有効または無効にします。

プロジェクトにプロファイルを適用するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティインベントリ**を選択します。
1. プロジェクトの隣にある縦方向の省略記号（{{< icon name="ellipsis_v" >}}）> **セキュリティ設定の管理**を選択します。
1. **セキュリティテスト**タブの**プロファイルベースのスキャナー設定**でスキャナーを見つけます。
1. オプション。カスタムプロファイルを適用するには、**プロファイル**ドロップダウンリストから選択します。
1. **デフォルトプロファイルの適用**、またはカスタムプロファイルの場合は**プロファイルの適用**を選択します。

スキャナーを無効にするには、スキャナーの隣にある縦方向の省略記号（{{< icon name="ellipsis_v" >}}）> **無効**を選択します。

{{< /tab >}}

{{< tab title="個々のサブグループ" >}}

サブグループにプロファイルを適用するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティインベントリ**を選択します。
1. グループの隣にある縦方向の省略記号（{{< icon name="ellipsis_v" >}}）> **サブグループプロジェクトのセキュリティスキャナーの管理**を選択します。
1. オプション。カスタムプロファイルを適用するには、**プロファイル**ドロップダウンリストから選択します。
1. 各スキャナーについて、**デフォルトプロファイルを全てに適用**、またはカスタムプロファイルの場合は**プロファイルを全てに適用**を選択します。

サブグループのスキャナーを無効にするには、**すべてで無効にする**を選択します。

{{< /tab >}}

{{< tab title="複数のグループまたはプロジェクト" >}}

時間を節約するために、複数のプロジェクトとサブグループに一度にセキュリティプロファイルを適用できます:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティインベントリ**を選択します。
1. プロファイルを適用する1つ以上のプロジェクトまたはサブグループを選択します。
1. **一括アクションを選択**ドロップダウンリストから、**セキュリティスキャナーの管理**を選択します。
1. オプション。カスタムプロファイルを適用するには、**プロフィール**ドロップダウンリストから選択します。
1. 各スキャナーについて、**デフォルトプロファイルを全てに適用**、またはカスタムプロファイルの場合は**プロファイルを全てに適用**を選択します。

選択したプロジェクトのスキャナーを無効にするには、**すべてで無効にする**を選択します。

自動トリアージと修正のプロファイルは、[自動トリアージと修正のプロファイルの前提要件](#automated-triage-and-remediation-profile)を満たした後にのみ実行されます。

自動トリアージと修正のプロファイルを複数のプロジェクトとサブグループに適用するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティインベントリ**を選択します。
1. プロファイルを適用する1つ以上のプロジェクトまたはサブグループを選択します。
1. **一括アクションを選択**ドロップダウンリストから、**自動トリアージと修正のプロファイルを適用する**を選択します。
1. プロファイルを選択してから、**プロファイルの適用**を選択します。
1. 確認ダイアログで、**プロファイルの適用**を選択します。

プロジェクトとサブグループの自動トリアージと修正をオフにするには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティインベントリ**を選択します。
1. 1つ以上のプロジェクトまたはサブグループを選択します。
1. **一括アクションを選択**ドロップダウンリストから、**自動トリアージと修正を無効にする**を選択します。
1. 確認ダイアログで、**無効にする**を選択します。

自動トリアージと修正をオフにすると、GitLabは新しい脆弱性のトリアージや修正を行わなくなります。フローがすでに開いたマージリクエストは開いたままになります。

{{< /tab >}}

{{< /tabs >}}

### トリアージと修正ウィザードで自動トリアージと修正のプロファイルを適用する {#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard}

前提条件: 

- グループのセキュリティマネージャー、メンテナー、またはオーナーロール、あるいは`apply_security_scan_profiles`権限を持つカスタムロールを持っていること。
- [自動トリアージと修正のプロファイルの前提要件](#automated-triage-and-remediation-profile)を満たしていること。

自動トリアージと修正のプロファイルを適用するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティ設定**を選択します。
1. **自動トリアージと修正**タブを選択します。
1. **プロファイルの適用**を選択します。まだプロファイルを持つプロジェクトがない場合は、**利用を開始**を選択します。
1. アプローチを選択します:
   - 1つのプロファイルをグループ全体に適用するには、**1つのプロファイルをグループ全体に適用** > **クイックセットアップの開始**を選択します。次に、どのプロジェクトにプロファイルを適用するかを選択します:
     - **すべてのプロジェクト**: 自動トリアージと修正がオフになっているプロジェクトを含む、すべてのプロジェクトにプロファイルを適用します。プロジェクトがすでに持っている自動トリアージと修正のプロファイルを置き換えます。
     - **ギャップを埋める**: プロファイルを持たないプロジェクトにのみプロファイルを適用します。
     - **既存のプロファイルを置き換える**: すでにプロファイルを持っているプロジェクトでのみ、プロファイルを置き換えます。

     別のプリセットを使用するには、**プロファイル**の横にある**プロファイルの変更**（{{< icon name="pencil" >}}）を選択します。
   - プロジェクトを選択するには、**プロジェクトとプロファイルを選択** > **高度なセットアップの開始**を選択します。プロジェクトを選択してから、プロファイルを選択します。
1. **機能のレビュー**ステップで、実行可能な機能を確認します。**無効** `<top-level group name>`の下にある機能は、そのグループに対して無効になっています。それでもプロファイルを適用できますが、それらの機能は[トップレベルグループに対して有効](../../duo_agent_platform/flows/foundational_flows/_index.md#turn-foundational-flows-on-or-off)になるまで実行されません。
1. 設定を確認してから、**設定を適用**を選択します。

GitLabは選択したプロジェクトにすぐにプロファイルを適用します。グループまたはサブグループの場合、GitLabはバックグラウンドでそのプロジェクトにプロファイルを適用します。

### スキャナー有効化ウィザードでプロファイルを適用する {#apply-profiles-with-the-scanner-enablement-wizard}

[スキャナー有効化ウィザード](scanner_enablement_wizard.md)を使用して、スキャナーカバレッジが不足しているプロジェクトにプロファイルを適用します。このウィザードでは、依存関係スキャン、SAST、シークレット検出を設定し、[セキュリティインベントリ](../security_inventory/_index.md)に表示されるカバレッジを更新します。

### GitLab CLIでプロファイルを適用する {#apply-profiles-with-the-gitlab-cli}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

[GitLab CLI](https://docs.gitlab.com/cli/security/config/)（`glab`）は、GitLabを操作するためのコマンドラインツールです。単一のプロジェクトのプロファイルの適用、削除、またはステータスの確認に使用します。

### GraphQL APIでプロファイルを適用する {#apply-profiles-with-the-graphql-api}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- `mode`引数は、GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/262310)されました。

{{< /history >}}

[GraphQL API](../../../api/graphql/getting_started.md)を使用して、サブグループとプロジェクトにプロファイルを適用します。プロファイルをグループに適用すると、GitLabはそのグループとサブグループ内のすべてのプロジェクトにプロファイルを適用します。

プロファイルを適用するには:

1. [`Group.availableSecurityScanProfiles`](../../../api/graphql/reference/objects.md#group)フィールドからプロファイルIDを取得します。
1. [`securityScanProfileAttach`](../../../api/graphql/reference/mutations.md#securityscanprofileattach)ミューテーションでプロファイルを適用します。例: 

   ```graphql
   mutation {
     securityScanProfileAttach(input: {
       securityScanProfileId: "gid://gitlab/Security::ScanProfile/sast",
       projectIds: ["gid://gitlab/Project/123"],
       groupIds: ["gid://gitlab/Group/456"]
     }) {
       errors
     }
   }
   ```

1つのミューテーション内のすべてのプロジェクトとグループは、同じトップレベルグループに属している必要があります。各ミューテーションは、プロジェクトIDとグループIDを合わせて最大100個まで受け入れます。

デフォルトでは、プロファイルはすべての対象プロジェクトで同じスキャンタイプの他のプロファイルを置き換えます。この動作を変更するには、`securityScanProfileAttach`ミューテーションの`mode`引数を[`SecurityScanProfileAttachMode`](../../../api/graphql/reference/enums.md#securityscanprofileattachmode)値に設定します。たとえば、まだプロファイルを持たないプロジェクトにのみプロファイルを適用するには、`FILL_PROFILE_GAPS`を使用します。プロファイルのスキャンタイプのスキャンカバレッジをすでに持っているプロジェクトもスキップするには、`FILL_SCAN_GAPS`を使用します。

`FILL_SCAN_GAPS`モードでは、プロジェクトが`analyzerType`に対して、`NOT_CONFIGURED`以外の`status`を持つ[`analyzerStatuses`](../../../api/graphql/reference/objects.md#analyzerprojectstatustype)エントリを持っている場合、そのスキャンタイプのスキャンカバレッジがあることになります。そのタイプのエントリがないプロジェクト、または`NOT_CONFIGURED`エントリを持つプロジェクトには、カバレッジがありません。シークレット検出とコンテナスキャンでは、パイプラインベースのスキャンのみがカバレッジとしてカウントされます。シークレットプッシュ保護とコンテナレジストリスキャンは、プロファイルの適用を妨げません。

`FILL_SCAN_GAPS`は、自動トリアージと修正のように、アナライザーステータスがないスキャンタイプのプロファイルでは使用できません。

プロファイルを削除するには、[`securityScanProfileDetach`](../../../api/graphql/reference/mutations.md#securityscanprofiledetach)ミューテーションを使用します。

## デフォルトプロファイル {#default-profiles}

GitLabは、最小限の設定でセキュリティスキャン、トリアージ、修正を有効にできるよう、事前設定されたデフォルトプロファイルを提供します。

| プロファイル | 説明 | 適用方法 |
| ------- | ----------- | ---------- |
| [シークレット検出](#secret-detection-profile) | 推奨設定でシークレットをスキャンします。 | [UI](#apply-profiles-in-the-ui)、[ウィザード](#apply-profiles-with-the-scanner-enablement-wizard)、[CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [SAST](#sast-profile) | 推奨設定でソースコードをスキャンします。 | [UI](#apply-profiles-in-the-ui)、[ウィザード](#apply-profiles-with-the-scanner-enablement-wizard)、[CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [依存関係スキャン](#dependency-scanning-profile) | 推奨設定で依存関係をスキャンします。 | [UI](#apply-profiles-in-the-ui)、[ウィザード](#apply-profiles-with-the-scanner-enablement-wizard)、[CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [依存関係スキャンの自動修正](#dependency-scanning-auto-remediation-profile) | 脆弱な依存関係をアップグレードするマージリクエストを開きます。 | [CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [自動トリアージと修正](#automated-triage-and-remediation-profile) | GitLab Duoトリアージフローと依存関係スキャンの自動修正をオンにします。 | [UI](#apply-profiles-in-the-ui)、[ウィザード](#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard)、[CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [ビジネスロジック](#business-logic-profile) | AIエージェントを使用してビジネスロジックの脆弱性を見つけます。 | [UI](#apply-profiles-in-the-ui)、[CLI](#apply-profiles-with-the-gitlab-cli)、[API](#apply-profiles-with-the-graphql-api) |
| [セキュリティレビュー](#security-review-profile) | ビジネスロジックスキャンを実行する代わりに、マージリクエストにレビュースレッドを投稿します。 | [API](#apply-profiles-with-the-graphql-api) |
| [SkillGuard](#skillguard-profile) | AIエージェントを使用して、AIエージェントのスキルファイル内のセキュリティリスクを見つけます。 | [UI](#apply-profiles-in-the-ui)、[API](#apply-profiles-with-the-graphql-api) |

### シークレット検出プロファイル {#secret-detection-profile}

シークレット検出プロファイルは、推奨設定でシークレットをスキャンします。プロファイルは、次のスキャントリガーをオンにします:

- **プッシュ保護**: すべてのGitプッシュイベントをスキャンし、シークレットが検出されたプッシュをブロックすることで、シークレットがコードベースに含まれるのを防ぎます。
- **マージリクエストパイプライン**: 開いているマージリクエストがあるブランチに新しいコミットがプッシュされるたびに、スキャンを実行します。結果には、マージリクエストによって新たに導入された脆弱性のみが含まれます。すべてのブランチが対象です。
- **デフォルトブランチパイプライン**: 変更がデフォルトブランチにマージまたはプッシュされたときに実行され、デフォルトブランチのセキュリティ状態の全体像を提供します。デフォルトブランチが対象です。

### SASTプロファイル {#sast-profile}

SASTプロファイルは、推奨設定でソースコードをスキャンします。プロファイルは、次のスキャントリガーをオンにします:

- **マージリクエストパイプライン**: 開いているマージリクエストがあるブランチに新しいコミットがプッシュされるたびに、スキャンを実行します。結果には、マージリクエストによって新たに導入された脆弱性のみが含まれます。すべてのブランチが対象です。
- **デフォルトブランチパイプライン**: 変更がデフォルトブランチにマージまたはプッシュされたときに実行され、デフォルトブランチのセキュリティ状態の全体像を提供します。デフォルトブランチが対象です。

### 依存関係スキャンプロファイル {#dependency-scanning-profile}

依存関係スキャンプロファイルは、推奨設定で依存関係をスキャンします。プロファイルは、次のスキャントリガーをオンにします:

- **マージリクエストパイプライン**: 開いているマージリクエストがあるブランチに新しいコミットがプッシュされるたびに、スキャンを実行します。結果には、マージリクエストによって新たに導入された脆弱性のみが含まれます。すべてのブランチが対象です。
- **デフォルトブランチパイプライン**: 変更がデフォルトブランチにマージまたはプッシュされたときに実行され、デフォルトブランチのセキュリティ状態の全体像を提供します。デフォルトブランチが対象です。

### 依存関係スキャンの自動修正プロファイル {#dependency-scanning-auto-remediation-profile}

{{< history >}}

- GitLab 19.2で依存関係スキャンの自動修正プロファイルが`security_remediation_profiles`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/604588)されました。デフォルトでは有効になっています。
- 機能フラグ`security_remediation_profiles`はGitLab 19.4で削除されました。
- GitLab 19.4で自動修正向けのトリアージおよび修正プロファイルのサポートが`triage_and_remediation_profile`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/253780)されました。デフォルトでは有効になっています。

{{< /history >}}

依存関係スキャンの自動修正プロファイルは、脆弱な依存関係を脆弱性のないバージョンに引き上げるマージリクエストを開きます。詳細については、[依存関係スキャンの自動修正](../remediate/dependency_scanning_auto_remediation.md)を参照してください。

### 自動トリアージおよび修正プロファイル {#automated-triage-and-remediation-profile}

{{< history >}}

- GitLab 19.4でトリアージおよび修正プロファイルが`triage_and_remediation_profile`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/622469)されました。デフォルトでは有効になっています。
- トリアージと修正プロファイルUIは、GitLab 19.6で`triage_and_remediation_profiles_ui`という名前の[機能フラグを使用して](../../../administration/feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/631416)されました。デフォルトでは有効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

自動トリアージと修正のプロファイルは、プロジェクトに対してGitLab Duoトリアージフローと依存関係スキャンの自動修正をオンにします。GitLab DuoのフローはAIを使用して検出結果を評価し、解決します。プロファイルでは、フローを単独で有効にすることも、同等のプロジェクト単位の設定が存在する場合はその設定を置き換えることもできます。

GitLabでは次の3つのプリセットが用意されています: Conservative、Standard、Proactive。それぞれのプリセットでは、各フローに異なる設定を適用するため、フローがどの範囲で、どの程度の頻度でトリガーされ、実行されるかを選択できます。プロファイルを作成し、独自に設定することもできます。

> [!note]
> プロジェクトには、依存関係スキャンの自動修正プロファイルとトリアージと修正プロファイルの両方を同時に関連付けることができます。その場合、GitLabは最初に適用されたプロファイルのみを使用します。もう一方のプロファイルの設定は無視されます。
>
> これらのフローのほとんどはAIネイティブであり、[GitLabクレジット](../../../subscriptions/gitlab_credits.md)を消費します。消費量は検出結果の数に応じて増加します。

前提条件: 

- [GitLab Duo Agent Platformの前提条件](../../duo_agent_platform/_index.md#prerequisites)を満たしていること。
- [トップレベルグループ](../../duo_agent_platform/flows/foundational_flows/_index.md#turn-foundational-flows-on-or-off)で、**基本フローを許可**と、使用する各フローを有効にしていること。フローはプロジェクトごとではなく、トップレベルグループに対して一度だけ有効にします。

各プリセットは、次のようにフローを設定します:

| フロー | `Triage and Remediation (Conservative)` | `Triage and Remediation (Standard)` | `Triage and Remediation (Proactive)` |
| ---- | ------------ | -------- | --------- |
| [SASTの誤検出判定](../vulnerabilities/false_positive_detection.md) | `high`以上、オンデマンド | `medium`以上、自動 | `info`以上、自動 |
| [SAST脆弱性の修正](../vulnerabilities/agentic_vulnerability_resolution.md) | `high`以上、オンデマンド、オープンなマージリクエストは最大5件 | `medium`以上、自動、オープンなマージリクエストは最大15件 | `info`以上、自動、マージリクエスト数の上限なし |
| [シークレット誤検出判定](../vulnerabilities/secret_false_positive_detection.md) | `high`以上、オンデマンド | `medium`以上、自動 | `info`以上、自動 |
| [依存関係スキャンの自動修正](../remediate/dependency_scanning_auto_remediation.md) | `high`以上、マイナーバージョンアップグレード、オープンなマージリクエストは最大5件、過去7日以内の修正バージョンをスキップ | `high`以上、マイナーバージョンのアップグレード、最大30件のオープンなマージリクエスト、過去7日間の修正バージョンをスキップ | `info`以上、メジャーバージョンのアップグレード、最大30件のオープンなマージリクエスト、過去7日間の修正バージョンをスキップ |

少なくとも1つのプロジェクトにプロファイルが設定されると、[セキュリティ設定ページ](#view-profile-details)の**自動トリアージと修正**タブには、次のように表示されます:

- **プロファイルのないプロジェクト**: 自動トリアージと修正のプロファイルを持たないプロジェクトの数。
- **グループの機能が無効**: トップレベルグループに対してオフになっているフロー。これらのフローは、どのプロジェクトでも実行されません。トップレベルグループのオーナーロールが割り当てられていない場合は、割り当てられている人にオンにしてもらうよう依頼してください。

このタブには、各プリセットがカバーする重大度と機能も一覧表示されます。

プロファイルを適用するには、[UIでプロファイルを適用する](#apply-profiles-in-the-ui)または[トリアージと修正ウィザードで自動トリアージと修正のプロファイルを適用する](#apply-an-automated-triage-and-remediation-profile-with-the-triage-and-remediation-wizard)を参照してください。

### ビジネスロジックプロファイル {#business-logic-profile}

{{< history >}}

- GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/257199)されました。

{{< /history >}}

ビジネスロジックプロファイルは、AIエージェントを使用して、認可の欠如、オブジェクトレベルのアクセス制御の不備、マスアサインメントなどのビジネスロジックの脆弱性を検出します。プロジェクトにプロファイルを適用すると、そのプロジェクトに対してスキャンがオンになります。

マージリクエストのHEADパイプラインが成功すると、マージリクエストで追加または変更されたファイルに対してスキャンが実行されます。デフォルトブランチのパイプラインではスキャンは実行されません。デフォルトブランチをスキャンするには、[GitLab Duo Chatからスキャンを開始](../business_logic_scanning/_index.md#start-a-scan-from-gitlab-duo-chat)してください。プロジェクトにCI/CDパイプラインがない場合、マージリクエストのスキャンは実行されません。詳細については、[ビジネスロジックスキャン](../business_logic_scanning/_index.md)を参照してください。

検出結果はマージリクエストセキュリティウィジェットに表示されます。代わりに検出結果をマージリクエストのレビュースレッドとして取得するには、[Security Reviewプロファイル](#security-review-profile)を適用します。

前提条件: 

- [トップレベルグループ](../../duo_agent_platform/flows/foundational_flows/_index.md#turn-foundational-flows-on-or-off)で**フロー実行を許可**、**基本フローを許可**、**ビジネスロジックセキュリティスキャン**フローを有効にします。

### Security Reviewプロファイル {#security-review-profile}

{{< details >}}

- ステータス: ベータ版

{{< /details >}}

{{< history >}}

- GitLab 19.6で[ベータ](../../../policy/development_stages_support.md#beta)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/602320)されました。

{{< /history >}}

Security Reviewプロファイルは、ビジネスロジックスキャンの代わりに[Security Review Flowを自動的に実行する](../security_review.md#run-reviews-automatically)ビジネスロジックプロファイルであり、検出結果はマージリクエストのレビュースレッドとしてのみ投稿されます。それらは[脆弱性レポート](../vulnerability_report/_index.md)やマージリクエストセキュリティウィジェットには追加されません。両方のビジネスロジックプロファイルがプロジェクトに適用されている場合、グループ内で最初に作成されたプロファイルが適用されます。Security Review Flowがトップレベルグループに対してオフになっている場合、このプロファイルが適用されたプロジェクトは代わりにビジネスロジックスキャンを実行します。GraphQL APIでこれを適用するには、プロファイルID `gid://gitlab/Security::ScanProfile/business_logic_security_review`を使用します。

前提条件: 

- [ビジネスロジックプロファイルの前提要件](#business-logic-profile)を満たしていること。
- トップレベルグループに対して[Security Review Flow](../security_review.md#prerequisites)をオンにします。

### SkillGuardプロファイル {#skillguard-profile}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.6で、`skillguard_analyzer`および`skillguard_scan_flow`という名前の[機能フラグを使用して](../../../administration/feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/issues/634364)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の可用性は機能フラグによって制御されます。詳細については、履歴を参照してください。

SkillGuardプロファイルは、AIエージェントを使用して、リポジトリ内の`SKILL.md`、`CLAUDE.md`、`AGENTS.md`などのAIエージェントのスキルファイルにあるセキュリティリスクを見つけます。プロンプトインジェクション、認証情報の流出、安全でないコマンド実行などのリスクを報告します。プロジェクトにプロファイルを適用すると、そのプロジェクトに対してスキャンがオンになります。

スキャンは、デフォルトブランチパイプラインが成功したときに実行されます。プロジェクトにCI/CDパイプラインがない場合、スキャンは実行されません。

SkillGuardは、検出結果をSASTレポートとして公開するため、他のスキャナーの検出結果とともに脆弱性レポートに表示されます。

前提条件: 

- トップレベルグループに対して**フロー実行を許可**、**基本フローを許可**、および**SkillGuardセキュリティスキャン**フロー[をオンにします](../../duo_agent_platform/flows/foundational_flows/_index.md#turn-foundational-flows-on-or-off)。
- インスタンスまたはトップレベルグループに対して**推奨ドメインを許可リストに含める**を[オンにします](../../duo_agent_platform/environment_sandbox.md#configure-network-access-controls-for-your-instance-or-group)。

## カスタムプロファイル {#custom-profiles}

{{< history >}}

- GitLab 19.3でシークレット検出スキャンプロファイル設定が[実験的機能](../../../policy/development_stages_support.md)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/606237)され、GraphQL APIでのみ利用できます。
- GitLab 19.4でSASTスキャンプロファイル設定が[実験的機能](../../../policy/development_stages_support.md)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/617070)され、GraphQL APIでのみ利用できます。
- GitLab 19.4でUIのカスタムプロファイルが`custom_scan_profiles_ui`[機能フラグ](../../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/624191)されました。デフォルトでは無効になっています。
- GitLab 19.5の[GitLab.com、GitLab Self-Managed、GitLab Dedicatedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259962)になりました。
- GitLab 19.5で依存関係スキャンのスキャンプロファイル設定が[実験的機能](../../../policy/development_stages_support.md#experiment)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/629403)され、GraphQL APIでのみ利用できます。
- UIでの依存関係スキャンのカスタムプロファイルは、GitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/634032)されました。
- SAST、依存関係スキャン、シークレット検出プロファイル向けの`runnerTags`設定は、GitLab 19.7で[実験](../../../policy/development_stages_support.md#experiment)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/636166)されました。

{{< /history >}}

カスタムプロファイルは、スキャナーが実行時に使用する設定を上書きします。ほとんどの設定は、そのスキャナーの既存のCI/CD変数にマップされます。`runnerTags`設定は、代わりにジョブの`tags`キーワードを設定します。

デフォルト設定がプロジェクトに合わない場合は、カスタムプロファイルを作成します。たとえば、カスタムプロファイルを使用して、次のことを行います:

- テストフィクスチャやベンダー提供のコードなどのパスをスキャンから除外します。
- オフライン環境などの場合、独自のコンテナレジストリからアナライザーイメージを取得します。
- FIPS準拠のアナライザーイメージを使用します。
- プロジェクトに適用されないSASTアナライザーをスキップします。
- シークレットについて、Gitの履歴全体をスキャンします。

カスタムプロファイルを一度に多くのプロジェクトに適用できます。各プロジェクトの`.gitlab-ci.yml`ファイルで同じCI/CD変数を設定する必要はありません。

UIまたはGraphQL APIで、シークレット検出、SAST、依存関係スキャンのプロファイルを作成できます。

### UIでカスタムプロファイルを作成する {#create-a-custom-profile-in-the-ui}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

前提条件: 

- トップレベルグループのセキュリティマネージャー、メンテナー、またはオーナーのロールが必要です。

UIでカスタムプロファイルを作成するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**セキュリティ** > **セキュリティ設定**を選択します。
1. **スキャナー**タブを選択します。
1. **シークレットの検出**、**静的アプリケーションセキュリティテスト(SAST)**、または**依存関係スキャン**の行で、**プロファイルの管理**を選択します。
1. **新しいプロファイルを作成**を選択します。
1. **名前**と**説明**を入力します。
1. **スキャントリガー**で、使用するトリガーをオンにします。
1. オプション。必要に応じて、**高度な設定**でオーバーライドする設定を追加します。
1. **プロファイルを作成**を選択します。

後でプロファイルを変更するには、プロファイルを選択してから縦方向の省略記号（{{< icon name="ellipsis_v" >}}） > **編集**を選択し、**変更を保存**を選択します。変更は、そのプロファイルを使用するすべてのプロジェクトに適用されます。

### GraphQL APIでカスタムプロファイルを作成する {#create-a-custom-profile-with-the-graphql-api}

前提条件: 

- トップレベルグループのセキュリティマネージャー、メンテナー、またはオーナーのロールが必要です。

GraphQL APIでカスタムプロファイルを作成するには、`securityScanProfileCreate`または`securityScanProfileUpdate`ミューテーションを使用します。カスタマイズしたい各トリガーで、プロファイルのスキャンタイプの設定オブジェクトを設定します:

- シークレット検出プロファイルの場合は`configuration.secretDetection`。
- SASTプロファイルの場合は`configuration.sast`。
- 依存関係スキャンプロファイルの場合は`configuration.dependencyScanning`。

各トリガーに指定できる設定項目は1つだけで、プロファイルのスキャンタイプと一致している必要があります。

デフォルトでは、`stripDefaults`引数によって、デフォルト値と一致するトリガー設定値はプロファイルを保存する前に削除されるため、オーバーライドした値だけが保持されます。

引数の完全なリストについては、[`securityScanProfileCreate`ミューテーション](../../../api/graphql/reference/mutations.md#securityscanprofilecreate)を参照してください。

### シークレット検出設定フィールド {#secret-detection-configuration-fields}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

各設定の詳細については、[シークレット検出](../secret_detection/_index.md)を参照してください。

| フィールド | UI設定 | 説明 | 対応するCI/CD変数 |
| ----- | ---------- | ----------- | ------------------------- |
| `secureAnalyzersPrefix` | **アナライザーイメージレジストリ** | アナライザーイメージのプル元となるコンテナレジストリのプレフィックス。 | `SECURE_ANALYZERS_PREFIX` |
| `imageSuffix` | **イメージバリアント**（デフォルト、FIPS） | アナライザーイメージ名に追加するサフィックス。`DEFAULT`または`FIPS`に設定します。 | `SECRET_DETECTION_IMAGE_SUFFIX` |
| `historicScan` | **過去のスキャン** | 現在の状態だけでなく、Git履歴全体をスキャンするかどうか。 | `SECRET_DETECTION_HISTORIC_SCAN` |
| `logOptions` | **ログのオプション** | スキャンするコミット範囲を制御するために`git log`に渡すオプション。 | `SECRET_DETECTION_LOG_OPTIONS` |
| `excludedPaths` | **除外するパス** | スキャンから除外するglobパス。 | `SECRET_DETECTION_EXCLUDED_PATHS` |
| `rulesetGitReference` | **ルールセットのGit参照** | 使用するリモートルールセット設定のGit参照。 | `SECRET_DETECTION_RULESET_GIT_REFERENCE` |
| `runnerTags` | **Runnerタグ** | プロファイルがパイプラインに追加するジョブのRunnerタグ。[`default:tags`](../../../ci/yaml/_index.md#default)を上書きします。最大20個のタグ、各タグは最大255文字です。タグにはカンマまたはCI/CD変数を含めることはできません。 | なし。ジョブの[`tags`](../../../ci/yaml/_index.md#tags)キーワードを設定します。 |

たとえば、カスタマイズしたマージリクエストパイプラインのトリガーを使用するシークレット検出プロファイルを作成するには:

```graphql
mutation {
  securityScanProfileCreate(input: {
    namespaceId: "gid://gitlab/Group/123",
    scanType: SECRET_DETECTION,
    name: "Custom secret detection profile",
    description: "Secret detection profile with a historic scan and path exclusions",
    triggers: [
      {
        triggerType: MERGE_REQUEST_PIPELINE,
        configuration: {
          secretDetection: {
            historicScan: true,
            excludedPaths: ["spec/**/*", "test/**/*"]
          }
        }
      }
    ]
  }) {
    scanProfile {
      id
      name
    }
    errors
  }
}
```

### SAST設定フィールド {#sast-configuration-fields}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

各設定の詳細については、[SAST](../sast/_index.md)を参照してください。

| フィールド | UI設定 | 説明 | 対応するCI/CD変数 |
| ----- | ---------- | ----------- | ------------------------- |
| `secureAnalyzersPrefix` | **アナライザーイメージレジストリ** | アナライザーイメージのプル元となるコンテナレジストリのプレフィックス。 | `SECURE_ANALYZERS_PREFIX` |
| `imageSuffix` | **イメージバリアント**（デフォルト、FIPS） | アナライザーイメージ名に追加するサフィックス。`DEFAULT`または`FIPS`に設定します。 | `SAST_IMAGE_SUFFIX` |
| `analyzerImageTag` | **アナライザーイメージタグ** | 使用するアナライザーイメージのタグ。すべてのSASTアナライザーに固定されたイメージタグをオーバーライドするため、特定のバージョンが必要な場合はアナライザーでエラーが発生する可能性があります。 | `SAST_ANALYZER_IMAGE_TAG` |
| `excludedAnalyzers` | **スキップするアナライザー** | スキャンから除外するアナライザー。 | `SAST_EXCLUDED_ANALYZERS` |
| `excludedPaths` | **除外するパス** | スキャンから除外するglobパス。 | `SAST_EXCLUDED_PATHS` |
| `advancedSastPartialScan` | **Advanced SASTの部分スキャン**（有効、無効） | GitLab高度なSASTの[差分ベーススキャン](../sast/gitlab_advanced_sast.md)を制御します。`DIFFERENTIAL`または`DISABLED`に設定します。 | `ADVANCED_SAST_PARTIAL_SCAN` |
| `gitlabAdvSastIncrScan` | **Advanced SASTのインクリメンタルスキャン** | GitLab高度なSASTで[増分スキャン](../sast/gitlab_advanced_sast.md)を有効にするかどうか。 | `GITLAB_ADV_SAST_INCR_SCAN` |
| `runnerTags` | **Runnerタグ** | プロファイルがパイプラインに追加するジョブのRunnerタグ。[`default:tags`](../../../ci/yaml/_index.md#default)を上書きします。最大20個のタグ、各タグは最大255文字です。タグにはカンマまたはCI/CD変数を含めることはできません。 | なし。ジョブの[`tags`](../../../ci/yaml/_index.md#tags)キーワードを設定します。 |

たとえば、カスタマイズしたマージリクエストパイプラインのトリガーを使用するSASTプロファイルを作成するには:

```graphql
mutation {
  securityScanProfileCreate(input: {
    namespaceId: "gid://gitlab/Group/123",
    scanType: SAST,
    name: "Custom SAST profile",
    description: "SAST profile with custom analyzer exclusions and Advanced SAST settings",
    triggers: [
      {
        triggerType: MERGE_REQUEST_PIPELINE,
        configuration: {
          sast: {
            excludedAnalyzers: ["eslint"],
            excludedPaths: ["spec/**/*", "test/**/*"],
            advancedSastPartialScan: DIFFERENTIAL,
            gitlabAdvSastIncrScan: true
          }
        }
      }
    ]
  }) {
    scanProfile {
      id
      name
    }
    errors
  }
}
```

### 依存関係スキャン設定フィールド {#dependency-scanning-configuration-fields}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

各設定の詳細については、[依存関係スキャン](../dependency_scanning/dependency_scanning_sbom/_index.md)を参照してください。

| フィールド | UI設定 | 説明 | 対応するCI/CD変数 |
| ----- | ---------- | ----------- | ------------------------- |
| `secureAnalyzersPrefix` | **アナライザーイメージレジストリ** | アナライザーイメージのプル元となるコンテナレジストリのプレフィックス。 | `SECURE_ANALYZERS_PREFIX` |
| `additionalCaCertBundle` | **CA証明書バンドル** | 信頼するCA証明書バンドル。このバンドルはシステムの証明書に追加され、スキャン中に他のツールでも使用されます。 | `ADDITIONAL_CA_CERT_BUNDLE` |
| `secureLogLevel` | **ログレベル**（Fatal、Error、Warning、Info、Debug） | アナライザーが使用するログレベル。`FATAL`、`ERROR`、`WARN`、`INFO`、`DEBUG`のいずれかに設定します。 | `SECURE_LOG_LEVEL` |
| `excludedPaths` | **除外するパス** | スキャンから除外するglobパス。 | `DS_EXCLUDED_PATHS` |
| `includeDevDependencies` | **開発依存関係を含む** | サポート対象のファイルをスキャンする際に、開発用およびテスト用の依存関係を含めるかどうか。 | `DS_INCLUDE_DEV_DEPENDENCIES` |
| `maxDepth` | **最大ディレクトリ深度** | アナライザーがスキャンするディレクトリの深さ。`-1`を指定すると、すべてのディレクトリをスキャンします。 | `DS_MAX_DEPTH` |
| `pipDependencyPath` | **pip依存関係パス** | 分析用のPythonパッケージをインストールするために使用するパス。 | `DS_PIP_DEPENDENCY_PATH` |
| `staticReachabilityEnabled` | **静的到達可能性** | [静的到達可能性](../dependency_scanning/static_reachability.md)を有効にするかどうか。 | `DS_STATIC_REACHABILITY_ENABLED` |
| `enableManifestFallback` | **Manifestフォールバック** | ロックファイルまたは依存関係グラフのエクスポートが利用できない場合に、マニフェストファイルをスキャンするかどうか。詳細については、[マニフェストフォールバック](../dependency_scanning/dependency_scanning_sbom/_index.md#manifest-fallback)を参照してください。 | `DS_ENABLE_MANIFEST_FALLBACK` |
| `pipcompileLockfileFileNamePattern` | **pipコンパイルロックファイル名のパターン** | 処理対象のpip-compileロックファイルを選択するグロブパターン。このパターンはファイル名のみに一致し、ディレクトリパスには一致しません。 | `DS_PIPCOMPILE_LOCKFILE_FILE_NAME_PATTERN` |
| `pipManifestFileNamePattern` | **pipマニフェスト名前パターン** | 依存関係解決とマニフェストスキャンで処理するpipマニフェストファイルを選択するグロブパターン。このパターンはファイル名のみに一致し、ディレクトリパスには一致しません。 | `DS_PIP_MANIFEST_FILE_NAME_PATTERN` |
| `enableVulnerabilityScan` | **脆弱性スキャン** | 生成されたSBOMの脆弱性分析を有効にするかどうか。 | `DS_ENABLE_VULNERABILITY_SCAN` |
| `apiTimeout` | **APIタイムアウト** | 脆弱性スキャンAPIリクエストのタイムアウト（秒単位）。5～300の範囲で指定します。 | `DS_API_TIMEOUT` |
| `apiScanDownloadDelay` | **APIダウンロード遅延** | スキャン結果をダウンロードする前の脆弱性スキャンAPIの初期遅延（秒単位）。1～120の範囲で指定します。 | `DS_API_SCAN_DOWNLOAD_DELAY` |
| `mavenDependencyPluginVersion` | **maven-dependency-pluginバージョン** | 依存関係の解決時に使用する`maven-dependency-plugin`のバージョン。 | `DS_MAVEN_DEPENDENCY_PLUGIN_VERSION` |
| `mavenArgs` | **Maven引数** | 依存関係の解決時にMavenに渡す追加の引数。 | `MAVEN_ARGS` |
| `gradleCliOpts` | **Gradleオプション** | 依存関係の解決時にGradleに渡す追加のコマンドラインオプション。 | `GRADLE_CLI_OPTS` |
| `disabledResolutionJobs` | **スキップする解決ジョブ**（Maven、Gradle、Python） | 無効にする解決ジョブのリスト。有効な値は`MAVEN`、`GRADLE`、`PYTHON`です。デフォルトでは、利用可能なすべての解決ジョブが有効になります。 | `DS_DISABLED_RESOLUTION_JOBS` |
| `mavenResolutionImage` | **Maven解決イメージ** | Maven依存関係解決ジョブで使用するイメージ。 | `DS_MAVEN_RESOLUTION_IMAGE` |
| `gradleResolutionImage` | **Gradle解決イメージ** | Gradle依存関係解決ジョブで使用するイメージ。 | `DS_GRADLE_RESOLUTION_IMAGE` |
| `pythonResolutionImage` | **Python解決イメージ** | Python依存関係解決ジョブで使用するイメージ。 | `DS_PYTHON_RESOLUTION_IMAGE` |
| `pipIndexUrl` | **pipインデックスのURL** | Python Package IndexのベースURL。 | `PIP_INDEX_URL` |
| `pipExtraIndexUrl` | **pipエクストラインデックスのURL** | `pipIndexUrl`に加えて使用するPythonパッケージインデックスの追加URL。 | `PIP_EXTRA_INDEX_URL` |
| `searchIgnoreHiddenDirs` | **非表示ディレクトリを無視する** | アナライザーがサポート対象のファイルを検索する際に、隠しディレクトリを無視するかどうか。 | `SEARCH_IGNORE_HIDDEN_DIRS` |
| `runnerTags` | **Runnerタグ** | プロファイルがパイプラインに追加するジョブのRunnerタグ。[`default:tags`](../../../ci/yaml/_index.md#default)を上書きします。最大20個のタグ、各タグは最大255文字です。タグにはカンマまたはCI/CD変数を含めることはできません。 | なし。ジョブの[`tags`](../../../ci/yaml/_index.md#tags)キーワードを設定します。 |

たとえば、カスタマイズしたマージリクエストパイプラインのトリガーを使用する依存関係スキャンプロファイルを作成するには:

```graphql
mutation {
  securityScanProfileCreate(input: {
    namespaceId: "gid://gitlab/Group/123",
    scanType: DEPENDENCY_SCANNING,
    name: "Custom dependency scanning profile",
    description: "Dependency scanning profile that excludes development dependencies and scans all directories",
    triggers: [
      {
        triggerType: MERGE_REQUEST_PIPELINE,
        configuration: {
          dependencyScanning: {
            includeDevDependencies: false,
            excludedPaths: ["spec/**/*", "test/**/*"],
            maxDepth: -1,
            staticReachabilityEnabled: true
          }
        }
      }
    ]
  }) {
    scanProfile {
      id
      name
    }
    errors
  }
}
```

## トラブルシューティング {#troubleshooting}

セキュリティ設定プロファイルを使用する際に、次の問題が発生する可能性があります。

### スキャナーのステータスがダッシュボードではアクティブだが、インベントリのツールチップでは有効になっていない {#scanner-status-is-active-in-the-dashboard-but-not-enabled-in-inventory-tooltip}

プロジェクトに新しいプロファイルが割り当てられている一方で、レガシー設定も使用されている場合に、この問題が発生することがあります。

この問題を解決するには:

1. 最も正確な現在のプロファイルの状態を確認するには、**セキュリティ設定**ページを確認してください。
1. 必要に応じて、`.gitlab-ci.yml`ファイルからレガシースキャナー設定を削除して、プロファイルベースの設定のみを使用します。
