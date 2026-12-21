---
stage: Software Supply Chain Security
group: Authorization
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: ロールと権限
description: GitLabの各ユーザーロールで利用可能な権限と機能について説明します。
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

ロールは、グループまたはプロジェクトにおけるユーザーの権限を定義します。

[管理者アクセス権](../administration/_index.md)を持つユーザーは、すべての権限を持ち、あらゆるアクションを実行できます。

## ロール {#roles}

{{< history >}}

- プランナーロールは、GitLab 17.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/482733)されました。
- GitLab 18.11でセキュリティマネージャーロールが[ベータ版](../policy/development_stages_support.md#beta)として[導入](https://gitlab.com/groups/gitlab-org/-/work_items/20123)されました。デフォルトでは無効になっています。
- GitLab 18.11の[GitLab.comで有効](https://gitlab.com/gitlab-org/gitlab/-/work_items/594930)になりました。

{{< /history >}}

ユーザーをグループまたはプロジェクトに追加する際は、そのユーザーにロールを割り当てます。ロールによって、そのユーザーの権限が決まります。[デフォルトロール](#default-roles)または[カスタムロール](custom_roles/_index.md)のいずれかを割り当てます。

ユーザーは、グループやプロジェクトごとに異なるロールを持つことができます。ユーザーには常に、最上位のロールの権限が適用されます。たとえば、ユーザーに次のロールが割り当てられている場合:

- 親グループのメンテナーロール
- そのグループ内のプロジェクトのデベロッパーロール

この場合、そのユーザーは、プロジェクトでメンテナーロールの権限を継承します。

割り当てられているロールを表示するには、[グループ](group/_index.md#view-group-members)または[プロジェクト](project/members/_index.md#view-project-members)の**メンバー**ページに移動します。

### デフォルトロール {#default-roles}

ロールは、権限が最も少ないものから最も多いものの順に並べられます。ゲスト、レポーター、デベロッパー、メンテナー、オーナーの各ロールは累積的であり、それぞれのロールには、その前のロールの権限のほとんどが含まれます。プランナーとセキュリティマネージャーのロールは、計画作業とセキュリティ作業に特化しているため、他のロールのすべての権限が含まれるわけではありません。ロールに特定の権限があるかどうかを確認するには、該当するテーブルを確認してください。

次のデフォルトロールを利用できます:

| ロール             | 説明 |
| ---------------- | ----------- |
| 最小アクセス   | プロジェクトにアクセスせず、限定的なグループ情報を表示できます。詳細については、[最小アクセス権を持つユーザー](#users-with-minimal-access)を参照してください。 |
| ゲスト            | イシューとエピックを表示し、コメントできます。コードのプッシュやリポジトリへのアクセスはできません。このロールは[非公開プロジェクトおよび内部プロジェクト](public_access.md)にのみ適用されます。 |
| プランナー          | イシュー、エピック、マイルストーン、イテレーションを作成および管理できます。プロジェクトの計画と追跡に重点を置いたロールであり、コード変更の表示や共同作業も可能です。 |
| レポーター         | コードの表示、イシューの作成、レポートの生成が可能です。コードのプッシュや保護ブランチの管理はできません。 |
| セキュリティマネージャー | セキュリティ脆弱性、コンプライアンス設定、監査イベントを表示および管理できます。コードのプッシュ権限を持たず、セキュリティ運用に重点を置いています。 |
| デベロッパー        | 保護されていないブランチへのコードのプッシュ、マージリクエストの作成、CI/CDパイプラインの実行が可能です。プロジェクトの設定を管理することはできません。 |
| メンテナー       | ブランチ、マージリクエスト、CI/CD設定、プロジェクトメンバーを管理します。プロジェクトを削除することはできません。 |
| オーナー            | プロジェクトまたはグループを完全に制御でき、削除や表示レベル設定も含まれます。 |

デフォルトでは、すべてのユーザーがトップレベルグループを作成し、ユーザー名を変更できます。[管理者アクセス権](../administration/user_settings.md)を持つユーザーは、この動作を変更できます。

<!--
Sort these permissions according the following rules in order:
1. By minimum role.
2. By the object being accessed (for example, issue, security dashboard, or pipeline)
3. By the action: view, create, change, edit, manage, run, delete, all others
4. Alphabetically.

List only one action (for example, view, create, or delete) per line.
It's okay to list multiple related objects per line (for example, "View pipelines and pipeline details").
-->

## グループ権限 {#group-permissions}

グループの唯一のオーナーでない限り、どのユーザーもグループから自分自身を削除できます。

次の表に、各ロールで利用できるグループの権限の一覧を示します。

> [!note]
> 最小アクセスロールには権限がないため、含まれていません。

### グループ {#groups}

[グループ機能](group/_index.md)のグループ権限:

| アクション                                                                                      | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| グループを閲覧                                                                                |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| グループ内のプロジェクトを[検索](search/_index.md)                                                |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| グループ内のサブグループを[検索](search/_index.md)する                                               |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| グループの[監査イベント](compliance/audit_events.md)を表示する[^developers-maintainers-view]                          |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| グループ内にプロジェクトを作成する[^developers-maintainers-owners]                                                        |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| サブグループを作成する[^maintainers-users-maintainer]                                                                |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトインテグレーション](project/integrations/_index.md)のカスタム設定を変更           |       |         |          |                  |           |            |   ✓   |
| [エピック](group/epics/_index.md)のコメントを編集（ユーザーを問わず投稿されたもの）                            |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクトをグループにフォーク                                                                   |       |         |          |                  |           |     ✓      |   ✓   |
| [請求](../subscriptions/manage_subscription.md#view-subscription)を表示する[^does-apply-subgroups]      |       |         |          |                  |           |            |   ✓   |
| グループの[使用量クォータ](storage_usage_quotas.md)ページを表示する[^does-apply-subgroups]                        |       |         |          |                  |           |            |   ✓   |
| [グループを移行](group/import/_index.md)                                                     |       |         |          |                  |           |            |   ✓   |
| グループをアーカイブ                                                                               |       |         |          |                  |           |            |   ✓   |
| グループを削除                                                                                |       |         |          |                  |           |            |   ✓   |
| グループを転送                                                                              |       |         |          |                  |           |            |   ✓   |
| [サブスクリプション、ストレージ、コンピューティング時間](../subscriptions/manage_seats.md#gitlabcom-billing-and-usage)を管理 |       |         |          |                  |           |            |   ✓   |
| [グループアクセストークン](group/settings/group_access_tokens.md)を管理                         |       |         |          |                  |           |            |   ✓   |
| グループの表示レベルを変更                                                               |       |         |          |                  |           |            |   ✓   |
| グループ設定を編集                                                                         |       |         |          |                  |           |            |   ✓   |
| プロジェクトテンプレートを設定                                                                 |       |         |          |                  |           |            |   ✓   |
| [SAML SSO](group/saml_sso/_index.md)を設定する[^does-apply-subgroups]                                 |       |         |          |                  |           |            |   ✓   |
| 通知メールを無効化                                                                 |       |         |          |                  |           |            |   ✓   |
| [プロジェクト](project/settings/import_export.md)をインポート                                         |       |         |          |                  |           |     ✓      |   ✓   |

[^developers-maintainers-view]: デベロッパーとメンテナーは、自分自身のアクションに基づくイベントのみを表示できます。詳細については、[前提要件](compliance/audit_events.md#prerequisites)を参照してください。
[^developers-maintainers-owners]: デベロッパー、メンテナー、オーナー: [インスタンス](../administration/settings/visibility_and_access_controls.md#define-which-roles-can-create-projects)または[グループ](group/_index.md#specify-who-can-add-projects-to-a-group)にプロジェクト作成ロールが設定されている場合にのみ適用されます。
    <br>デベロッパー: デベロッパーは、[デフォルトブランチ保護](group/manage.md#change-the-default-branch-protection-of-a-group)が「部分的に保護」または「保護なし」に設定されている場合にのみ、新しいプロジェクトのデフォルトブランチにコミットをプッシュできます。
[^maintainers-users-maintainer]: メンテナー: メンテナーロールを持つユーザーが[サブグループを作成できる](group/subgroups/_index.md#change-who-can-create-subgroups)場合にのみ有効です。
[^does-apply-subgroups]: サブグループには適用されません。

### グループ分析 {#group-analytics}

[分析](analytics/_index.md)機能（バリューストリーム、プロダクト分析、インサイトなど）のグループ権限:

| アクション                                                             | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------ | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [GitLab DuoとSDLCのトレンド](analytics/duo_and_sdlc_trends.md)を表示                        |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インサイト](project/insights/_index.md)を表示                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インサイト](project/insights/_index.md)チャートを表示                 |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [イシュー分析](group/issues_analytics/_index.md)を表示           |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コントリビュート分析を表示                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| バリューストリーム分析を表示                                        |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [生産性分析](analytics/productivity_analytics.md)を表示 |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [グループのDevOps導入状況](group/devops_adoption/_index.md)を表示      |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| メトリクスダッシュボードの注釈を表示                                 |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| メトリクスダッシュボードの注釈を管理                               |       |         |          |                  |     ✓     |     ✓      |   ✓   |

### グループアプリケーションセキュリティ {#group-application-security}

依存関係管理、セキュリティアナライザー、セキュリティポリシー、脆弱性管理などの[アプリケーションセキュリティ](application_security/secure_your_application.md)機能のグループ権限。

| アクション                                                                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [依存関係リスト](application_security/dependency_list/_index.md)を表示           |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [脆弱性レポート](application_security/vulnerability_report/_index.md)を表示 |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [セキュリティダッシュボード](application_security/security_dashboard/_index.md)を表示     |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [セキュリティポリシープロジェクト](application_security/policies/_index.md)を作成        |       |         |          |                  |           |            |   ✓   |
| [セキュリティポリシープロジェクト](application_security/policies/_index.md)を割り当て        |       |         |          |                  |           |            |   ✓   |

### グループCI/CD {#group-cicd}

Runner、変数、保護環境などの[CI/CD](../ci/_index.md)機能のグループ権限:

| アクション                                | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| インスタンスRunnerを表示                  |   ✓   |    ✓    |     ✓    |        ✓         |     ✓     |     ✓      |   ✓   |
| グループRunnerを表示                    |       |         |          |                  |           |     ✓      |   ✓   |
| グループレベルのKubernetesクラスターを管理 |       |         |          |                  |           |     ✓      |   ✓   |
| グループRunnerを管理                  |       |         |          |                  |           |            |   ✓   |
| グループレベルのCI/CD変数を管理    |       |         |          |                  |           |            |   ✓   |
| グループの保護環境を管理   |       |         |          |                  |           |            |   ✓   |

### グループコンプライアンス {#group-compliance}

コンプライアンスセンター、監査イベント、コンプライアンスフレームワーク、ライセンスなどの[コンプライアンス](compliance/_index.md)機能のグループ権限。

| アクション                                                                                 | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [監査イベント](compliance/audit_events.md)を表示する[^users-view-events]                           |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [依存関係リスト](application_security/dependency_list/_index.md)のライセンスを表示     |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [コンプライアンスセンター](compliance/compliance_center/_index.md)を表示                       |       |         |          |        ✓         |           |            |   ✓   |
| [コンプライアンスフレームワーク](compliance/compliance_frameworks/_index.md)を管理             |       |         |          |        ✓         |           |            |   ✓   |
| [コンプライアンスフレームワーク](compliance/compliance_frameworks/_index.md)をプロジェクトに割り当て |       |         |          |        ✓         |           |            |   ✓   |
| [監査ストリーム](compliance/audit_event_streaming.md)を管理                            |       |         |          |        ✓         |           |            |   ✓   |

[^users-view-events]: ユーザーは、自分のアクションに基づくイベントのみを表示できます。詳細については、[前提条件](compliance/audit_events.md#prerequisites)を参照してください。

### グループGitLab Duo {#group-gitlab-duo}

[GitLab Duo](gitlab_duo/_index.md)のグループ権限:

| アクション                                                                                                     | 非メンバー | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ---------------------------------------------------------------------------------------------------------- | :--------: | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| GitLab Duoの機能を使用する[^user-duo-pro]                                                                       |            |   ✓   |     ✓   |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [GitLab Duo機能の可用性](gitlab_duo/turn_on_off.md#for-a-group-or-subgroup)を設定             |            |       |         |          |                  |           |     ✓      |   ✓   |
| [GitLab Duo Self Hosted](../administration/gitlab_duo_self_hosted/configure_duo_features.md)を設定     |            |       |         |          |                  |           |            |   ✓   |
| [ベータ版および実験的機能](gitlab_duo/turn_on_off.md#turn-on-beta-and-experimental-features)を有効化  |            |       |         |          |                  |           |            |   ✓   |
| [GitLab Duoシート](../subscriptions/subscription-add-ons.md#purchase-additional-gitlab-duo-seats)を購入 |            |       |         |          |                  |           |            |   ✓   |

[^user-duo-pro]: ユーザーがGitLab Duo ProまたはGitLab Duo Enterpriseを使用している場合、[そのGitLab Duoアドオンにアクセスするには、ユーザーにシートを割り当てる必要があります](../subscriptions/subscription-add-ons.md#assign-gitlab-duo-seats)。ユーザーがGitLab Duo Coreを使用している場合、他の要件はありません。

### グループパッケージとレジストリ {#group-packages-and-registries}

[パッケージとコンテナレジストリ](packages/_index.md)のグループ権限:

| アクション                                          | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ----------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| コンテナレジストリのイメージをプルする[^guests-view-events]     |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 依存プロキシでコンテナイメージをプル |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コンテナレジストリイメージを削除                |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 仮想レジストリを設定                    |       |         |          |                  |           |     ✓      |   ✓   |
| 仮想レジストリからアーティファクトをプル        |   ✓   |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |

[^guests-view-events]: ゲストは、自分のアクションに基づくイベントのみを表示できます。

[パッケージレジストリ](packages/_index.md)のグループ権限:

| アクション                                   | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ---------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| パッケージをプル                            |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| パッケージを公開                         |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| パッケージを削除                          |       |         |          |                  |           |     ✓      |   ✓   |
| パッケージ設定を管理                  |       |         |          |                  |           |            |   ✓   |
| 依存プロキシのクリーンアップポリシーを管理 |       |         |          |                  |           |            |   ✓   |
| 依存プロキシを有効化                  |       |         |          |                  |           |            |   ✓   |
| 依存プロキシを無効化                 |       |         |          |                  |           |            |   ✓   |
| グループ依存プロキシをパージ         |       |         |          |                  |           |            |   ✓   |
| パッケージリクエスト転送を有効化        |       |         |          |                  |           |            |   ✓   |
| パッケージリクエスト転送を無効化       |       |         |          |                  |           |            |   ✓   |

### グループプランニング {#group-planning}

| アクション                                                                              | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ----------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| エピックを表示                                                                           |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| エピックを[検索](search/_index.md)する[^permission-view-epic]                                       |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [エピック](group/epics/_index.md)にイシューを追加する[^group-planning-permission-view-epic]                         |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [子エピック](work_items/child_items.md#work-with-multi-level-hierarchies)を追加する[^permission-view-parent] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 親エピックを追加する[^group-planning-permission-view-parent]                                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 内部メモを追加                                                                  |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| エピックを作成                                                                        |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| エピックの詳細を更新                                                                 |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [エピックボード](group/epics/epic_boards.md)を管理                                    |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| エピックを削除する[^users-who-don]                                                           |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |

[^permission-view-epic]: [エピックを表示する](group/epics/manage_epics.md#who-can-view-an-epic)権限が必要です。
[^group-planning-permission-view-epic]: [エピックを表示する](group/epics/manage_epics.md#who-can-view-an-epic)権限と、イシューを編集する権限が必要です。
[^permission-view-parent]: 親エピックと子エピックを[表示する](group/epics/manage_epics.md#who-can-view-an-epic)権限が必要です。
[^group-planning-permission-view-parent]: 親エピックを[表示する](group/epics/manage_epics.md#who-can-view-an-epic)権限が必要です。
[^users-who-don]: プランナーまたはオーナーのロールを持たないユーザーは、自分が作成したエピックのみを削除できます。

[Wiki](project/wiki/group.md)のグループ権限:

| アクション                                              | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| グループWikiを表示する[^guests-addition-group]                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| グループWikiを[検索](search/_index.md)する[^group-planning-guests-addition-group] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| グループWikiページを作成                             |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |
| グループWikiページを編集                               |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |
| グループWikiページを削除                             |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |

[^guests-addition-group]: ゲスト: さらに、グループが公開または内部に設定されている場合、グループを表示できるすべてのユーザーはグループWikiページも表示できます。
[^group-planning-guests-addition-group]: ゲスト: さらに、グループが公開または内部の場合、グループを表示できるすべてのユーザーは、グループWikiページを検索することもできます。

### グループリポジトリ {#group-repositories}

マージリクエスト、プッシュルール、デプロイトークンなどの[リポジトリ](project/repository/_index.md)機能のグループ権限。

| アクション                                                                                 | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
|----------------------------------------------------------------------------------------|:-----:|:-------:|:--------:|:----------------:|:---------:|:----------:|:-----:|
| [デプロイトークン](project/deploy_tokens/_index.md)を管理                                |       |         |          |                  |           |            |   ✓   |
| [マージリクエストの設定](group/manage.md#group-merge-request-approval-settings)を管理 |       |         |          |                  |           |            |   ✓   |
| [プッシュルール](project/repository/push_rules.md#group-push-rules)を管理         |       |         |          |                  |           |            |   ✓   |

### グループのSecrets Manager {#group-secrets-manager}

[GitLab Secrets Manager](../ci/secrets/secrets_manager/_index.md)のグループ権限:

| アクション                                                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
|------------------------------------------------------------------|:-----:|:-------:|:--------:|:----------------:|:---------:|:----------:|:-----:|
| GitLab Secrets Managerを有効にする[^com-top-level]                    |       |         |          |                  |           |            |   ✓   |
| シークレット一覧からSecrets Managerの設定を開く              |       |         |          |                  |           |            |   ✓   |
| シークレットの権限を管理する                                   |       |         |          |                  |           |            |   ✓   |
| シークレットのメタデータを読み取る                                             |       |         |          |                  |           |            |   ✓   |
| シークレットを作成、更新、削除する[^owners-grant-action]         |       |         |          |                  |           |            |   ✓   |
| シークレットを作成する（更新権限なし）[^owners-grant-action] |       |         |          |                  |           |            |   ✓   |
| シークレットを更新する（作成権限なし）[^owners-grant-action] |       |         |          |                  |           |            |   ✓   |
| シークレットの値を読み取る[^secret-values]                                |       |         |          |                  |           |            |       |

[^com-top-level]: GitLab.comでは、トップレベルグループのオーナーのみが、サブグループおよびプロジェクトに対してSecrets Managerを有効にできます。GitLab Self-Managedでは、管理者がインスタンスに対してそれを有効にする必要があります。
[^owners-grant-action]: オーナーは、これらの操作を他のロール、特定のユーザー、またはカスタムロールに付与できます。[シークレットの権限を管理する](../ci/secrets/secrets_manager/_index.md#manage-secrets-permissions)を参照してください。
[^secret-values]: シークレットの値をどのロールも読み取ることはできません。CI/CDジョブは、ジョブ認証を通じて値を読み取ります。[外部アプリケーションおよびツール](../ci/secrets/secrets_manager/external-tools.md)は、Secrets Manager APIを通じて値を読み取りますが、これはそのシークレットに対して読み取り権限が付与されている場合に限られます。

### グループユーザー管理 {#group-user-management}

ユーザー管理のグループ権限:

| アクション                          | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| メンバーの2FAステータスを表示      |       |         |          |                  |           |            |   ✓   |
| 2FAステータスによるメンバーのフィルタリング    |       |         |          |                  |           |            |   ✓   |
| グループメンバーを管理            |       |         |          |                  |           |            |   ✓   |
| グループレベルのカスタムロールを管理 |       |         |          |                  |           |            |   ✓   |
| グループにグループを共有（招待） |       |         |          |                  |           |            |   ✓   |

### グループワークスペース {#group-workspaces}

ワークスペースのグループ権限:

| アクション                                                    | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| グループにマッピングされたワークスペースクラスターエージェントを表示           |       |         |          |                  |           |     ✓      |   ✓   |
| ワークスペースクラスターエージェントとグループのマッピングを追加または解除 |       |         |          |                  |           |            |   ✓   |

## プロジェクト権限 {#project-permissions}

ユーザーのロールによって、プロジェクトで持つ権限が決まります。オーナーロールはすべての権限を提供しますが、次のロールでのみ使用できます:

- グループおよびプロジェクトのオーナー。
- 管理者。

個人の[ネームスペース](namespace/_index.md)オーナーについて:

- ネームスペース内のプロジェクトではメンテナーロールとして表示されますが、実際にはオーナーロールと同じ権限を持っています。
- ネームスペース内の新しいプロジェクトでは、オーナーロールとして表示されます。

[保護ブランチ設定](project/repository/branches/protection_rules.md)を構成する際、ロールを選択すると、そのロールおよびそれより上位のすべてのロールを持つユーザーにアクセス権が付与されます。たとえば、保護ブランチの設定で**メンテナー**を選択した場合、メンテナーロールとオーナーロールの両方のユーザーがそのアクションを実行できます。

プロジェクトメンバーの管理方法の詳細については、[プロジェクトのメンバー](project/members/_index.md)を参照してください。

次の表に、各ロールで利用できるプロジェクトの権限の一覧を示します。

> [!note]
> 最小アクセスロールには権限がないため、含まれていません。

### プロジェクト {#projects}

[プロジェクト機能](project/organize_work_with_projects.md)のプロジェクト権限:

| アクション                                                                                 | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| プロジェクトをダウンロードする[^guest-role-limited]                                                          |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コメントを残す                                                                         |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 画像上のコメント（任意のユーザーが投稿したもの）を再配置する[^applies-comments-design]                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インサイト](project/insights/_index.md)を表示                                            |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [要件](project/requirements/_index.md)を表示                                    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [タイムトラッキング](project/time_tracking.md)レポートを表示する[^guest-role-limited]                    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [スニペット](snippets.md)を表示                                                           |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [スニペット](snippets.md)とコメントを[検索](search/_index.md)                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [プロジェクトトラフィック統計](../api/project_statistics.md)を表示                        |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [スニペット](snippets.md)を作成                                                         |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [リリース](project/releases/_index.md)を表示する[^guest-users-access]                               |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [リリース](project/releases/_index.md)を管理する[^tag-protected-depends]                             |       |         |          |                  |           |     ✓      |   ✓   |
| [Webhook](project/integrations/webhooks.md)を設定                                 |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトアクセストークン](project/settings/project_access_tokens.md)を管理する[^self-managed-project] |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトをエクスポート](project/settings/import_export.md)                                    |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクト名を変更                                                                         |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクトバッジを編集                                                                    |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクト設定を編集                                                                  |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクト機能の表示レベル](public_access.md)を変更する[^maintainer-owner-change]              |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトインテグレーション](project/integrations/_index.md)のカスタム設定を変更      |       |         |          |                  |           |     ✓      |   ✓   |
| 他のユーザーが投稿したコメントを編集                                                    |       |         |          |                  |           |     ✓      |   ✓   |
| [デプロイキー](project/deploy_keys/_index.md)を追加                                       |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトオペレーション](../operations/_index.md)を管理                                   |       |         |          |                  |           |     ✓      |   ✓   |
| [使用量クォータ](storage_usage_quotas.md)ページを表示                                      |       |         |          |                  |           |     ✓      |   ✓   |
| [スニペット](snippets.md)を全体削除                                                |       |         |          |                  |           |     ✓      |   ✓   |
| [スニペット](snippets.md)を全体編集                                                  |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクトをアーカイブ                                                                        |       |         |          |                  |           |            |   ✓   |
| プロジェクトの表示レベルを変更                                                        |       |         |          |                  |           |            |   ✓   |
| プロジェクトを削除                                                                         |       |         |          |                  |           |            |   ✓   |
| 通知メールを無効化                                                            |       |         |          |                  |           |            |   ✓   |
| プロジェクトを転送                                                                       |       |         |          |                  |           |            |   ✓   |

[^guest-role-limited]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)には、プロジェクトが内部であっても、明示的なアクセス権（少なくとも**レポーター**ロール）を付与する必要があります。GitLab.comでゲストロールを持つユーザーは、内部の表示レベルが利用できないため、公開プロジェクトでのみこのアクションを実行できます。
[^applies-comments-design]: [デザイン管理](project/issues/design_management.md)のデザインに対するコメントにのみ適用されます。
[^guest-users-access]: ゲストユーザーは、アセットをダウンロードするためにGitLabの[**リリース**](project/releases/_index.md)にアクセスできますが、ソースコードのダウンロードや[コミットやリリースエビデンスなどのリポジトリ情報](project/releases/_index.md#view-a-release-and-download-assets)の閲覧は許可されていません。
[^tag-protected-depends]: [タグが保護されている](project/protected_tags.md)場合、これはデベロッパーとメンテナーに付与されているアクセス権によって異なります。
[^self-managed-project]: GitLab Self-Managedの場合、プロジェクトアクセストークンは全プランで利用できます。GitLab.comでは、プロジェクトアクセストークンはPremiumおよびUltimateプランでサポートされています（[トライアルライセンス](https://about.gitlab.com/free-trial/)を除く）。
[^maintainer-owner-change]: [プロジェクトの表示レベル](public_access.md)が非公開に設定されている場合、メンテナーまたはオーナーはプロジェクトの機能の表示レベルを変更できません。

    <!-- markdownlint-enable MD029 -->

[GitLab Pages](project/pages/_index.md)のプロジェクト権限:

| アクション                                                                                 | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [アクセス制御](project/pages/pages_access_control.md)で保護されたGitLab Pagesを表示 |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| GitLab Pagesを管理                                                                    |       |         |          |                  |           |     ✓      |   ✓   |
| GitLab Pagesのドメインと証明書を管理                                            |       |         |          |                  |           |     ✓      |   ✓   |
| GitLab Pagesを削除                                                                    |       |         |          |                  |           |     ✓      |   ✓   |

### プロジェクト分析 {#project-analytics}

バリューストリーム、使用状況トレンド、プロダクト分析、インサイトなどの[分析](analytics/_index.md)機能のプロジェクト権限。

| アクション                                                                                     | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------------------ | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [イシュー分析](group/issues_analytics/_index.md)を表示                                   |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [バリューストリーム分析](group/value_stream_analytics/_index.md)を表示                      |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [CI/CD分析](analytics/ci_cd_analytics.md)を表示                                       |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [コードレビュー分析](analytics/code_review_analytics.md)を表示                           |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [DORAメトリクス](analytics/ci_cd_analytics.md)を表示                                          |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [マージリクエスト分析](analytics/merge_request_analytics.md)を表示                       |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [リポジトリ分析](analytics/repository_analytics.md)を表示                             |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [バリューストリームダッシュボード](analytics/value_streams_dashboard.md)を表示する                        |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [GitLab DuoとSDLCのトレンド](analytics/duo_and_sdlc_trends.md)を表示                        |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |

### プロジェクトアプリケーションセキュリティ {#project-application-security}

依存関係管理、セキュリティアナライザー、セキュリティポリシー、脆弱性管理などの[アプリケーションセキュリティ](application_security/secure_your_application.md)機能のプロジェクト権限。

| アクション                                                                                                                              | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ----------------------------------------------------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [依存関係リスト](application_security/dependency_list/_index.md)を表示                                                              |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [依存関係リスト](application_security/dependency_list/_index.md)のライセンスを表示                                                  |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [セキュリティダッシュボード](application_security/security_dashboard/_index.md)を表示                                                        |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [脆弱性レポート](application_security/vulnerability_report/_index.md)を表示                                                    |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [脆弱性を手動で](application_security/vulnerability_report/_index.md#manually-add-a-vulnerability)作成                   |       |         |          |        ✓         |           |     ✓      |   ✓   |
| 脆弱性検出結果から[イシュー](application_security/vulnerabilities/_index.md#create-a-gitlab-issue-for-a-vulnerability)を作成 |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [オンデマンドDASTスキャン](application_security/dast/on-demand_scan.md)を作成                                                          |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [オンデマンドDASTスキャン](application_security/dast/on-demand_scan.md)を実行                                                             |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [個々のセキュリティポリシー](application_security/policies/_index.md)を作成                                                      |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [個々のセキュリティポリシー](application_security/policies/_index.md)を変更                                                      |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [個々のセキュリティポリシー](application_security/policies/_index.md)を削除                                                      |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [CVE IDリクエスト](application_security/cve_id_request.md)を作成                                                                     |       |         |          |                  |           |     ✓      |   ✓   |
| 脆弱性のステータスを変更する[^admin-vulnerability-permission]                                                                                            |       |         |          |        ✓         |           |     ✓      |   ✓   |
| [セキュリティポリシープロジェクト](application_security/policies/_index.md)を作成                                                           |       |         |          |                  |           |            |   ✓   |
| [セキュリティポリシープロジェクト](application_security/policies/_index.md)を割り当て                                                           |       |         |          |                  |           |            |   ✓   |
| [SAST脆弱性の修正](application_security/vulnerabilities/agentic_vulnerability_resolution.md)を設定する[^security-managers-configure]    |       |         |          |        ✓         |           |     ✓      |   ✓   |
| [SASTの誤検知の検出](application_security/vulnerabilities/false_positive_detection.md)を設定する[^security-managers-configure]            |       |         |          |        ✓         |           |     ✓      |   ✓   |
| [シークレット検出の誤検知の検出](application_security/vulnerabilities/secret_false_positive_detection.md)を設定する[^security-managers-configure] |       |         |          |        ✓         |           |     ✓      |   ✓   |
| その他の[セキュリティ設定](application_security/detect/security_configuration.md)を管理する[^security-managers-manage]                         |       |         |          |        ✓         |           |     ✓      |   ✓   |

[^admin-vulnerability-permission]: `admin_vulnerability`権限は、GitLab 17.0でデベロッパーロールから[削除](https://gitlab.com/gitlab-org/gitlab/-/issues/412693)されました。
[^security-managers-configure]: セキュリティマネージャーは、**設定 > 一般 > GitLab Duo**でこれらの設定を構成できます。
[^security-managers-manage]: セキュリティマネージャーは、UI（**セキュリティ > セキュリティ設定**）を通じてのみ、その他のセキュリティ設定を管理できます。

### プロジェクトCI/CD {#project-cicd}

一部のロールに対する[GitLab CI/CD](../ci/_index.md)権限は、次の設定で変更できます:

- [プロジェクトベースのパイプラインの表示レベル](../ci/pipelines/settings.md#change-which-users-can-view-your-pipelines): 公開に設定されている場合、ゲストまたはプランナーのロールを持つプロジェクトメンバーに、特定のCI/CD機能へのアクセス権が付与されます。
- [パイプラインの表示レベル](../ci/pipelines/settings.md#change-pipeline-visibility-for-non-project-members-in-public-projects): **アクセスできる人すべて**に設定すると、特定のCI/CD「表示」機能へのアクセスがプロジェクトメンバー以外のユーザーに許可されます。

プロジェクトオーナーはリストされているすべてのアクションを実行でき、パイプラインを削除できます。

| アクション                                                                                                      | 非メンバー | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー |
| ----------------------------------------------------------------------------------------------------------- | :--------: | :---: | :-----: | :------: | :--------------: | :-------: | :--------: |
| インスタンスRunnerを表示                                                                                        |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| 既存のアーティファクトを表示する[^existing-artifacts]                                                                        |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| ジョブの一覧を表示する[^non-members-project]                                                                              |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| アーティファクトを表示する[^project-ci-non-members-project]                                                                                 |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| アーティファクトをダウンロードする[^project-ci-non-members-project]                                                                             |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| [環境](../ci/environments/_index.md)を表示する[^non-members-guests-planners]                                              |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| ジョブログとジョブ詳細ページを表示する[^non-members-project]                                                             |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| パイプラインとパイプライン詳細ページを表示する[^non-members-project]                                                      |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| MR内のパイプラインタブを表示する[^mr-pipelines-planners]                                                                       |     ✓      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |
| [パイプラインの脆弱性](application_security/detect/security_scanning_results.md#view-pipeline-security-report)を表示 |            |       |         |          |        ✓         |     ✓     |     ✓      |
| 保護環境のデプロイジョブを実行する[^reporters-user-part]                                                 |            |       |         |    ✓     |                  |     ✓     |     ✓      |
| [Kubernetesエージェント](clusters/agent/_index.md)を表示                                                      |            |       |         |          |                  |     ✓     |     ✓      |
| プロジェクトの[セキュアファイル](../api/secure_files.md)を表示                                                         |            |       |         |          |                  |     ✓     |     ✓      |
| プロジェクトの[セキュアファイル](../api/secure_files.md)をダウンロード                                                     |            |       |         |          |                  |     ✓     |     ✓      |
| [デバッグログの生成](../ci/variables/variables_troubleshooting.md#enable-debug-logging)を使用してジョブを表示          |            |       |         |          |                  |     ✓     |     ✓      |
| [環境](../ci/environments/_index.md)を作成                                                         |            |       |         |          |                  |     ✓     |     ✓      |
| [環境](../ci/environments/_index.md)を削除                                                         |            |       |         |          |                  |     ✓     |     ✓      |
| [環境](../ci/environments/_index.md)を停止                                                           |            |       |         |          |                  |     ✓     |     ✓      |
| CI/CDパイプラインまたはジョブを実行、再実行、または再試行する[^security-managers-run]                                                    |            |       |         |          |        ✓         |     ✓     |     ✓      |
| 保護ブランチに対してCI/CDパイプラインまたはジョブを実行、再実行、または再試行する[^developers-maintainers-user]                              |            |       |         |          |                  |     ✓     |     ✓      |
| ジョブログまたはジョブアーティファクトを削除する[^developers-job-triggered]                                                               |            |       |         |          |                  |     ✓     |     ✓      |
| [レビューアプリ](../ci/review_apps/_index.md)を有効化                                                           |            |       |         |          |                  |     ✓     |     ✓      |
| ジョブをキャンセルする[^cancellation-permissions-restricted]                                                                                    |            |       |         |          |                  |     ✓     |     ✓      |
| [Terraform](infrastructure/_index.md)ステートを読み取る                                                            |            |       |         |          |                  |     ✓     |     ✓      |
| [インタラクティブWebターミナル](../ci/interactive_web_terminal/_index.md)を実行する[^developers-maintainers-job]                     |            |       |         |          |                  |     ✓     |     ✓      |
| パイプラインエディタを使用                                                                                         |            |       |         |          |                  |     ✓     |     ✓      |
| プロジェクトRunnerを表示する[^maintainers-must-maintainer]                                                                           |            |       |         |          |        ✓         |           |     ✓      |
| プロジェクトRunnerを管理する[^maintainers-must-maintainer]                                                                         |            |       |         |          |                  |           |     ✓      |
| プロジェクトRunnerを削除する[^project-ci-maintainers-must-maintainer]                                                                        |            |       |         |          |                  |           |     ✓      |
| [Kubernetesエージェント](clusters/agent/_index.md)を管理                                                    |            |       |         |          |                  |           |     ✓      |
| CI/CD設定を管理                                                                                       |            |       |         |          |                  |           |     ✓      |
| ジョブトリガーを管理                                                                                         |            |       |         |          |                  |           |     ✓      |
| プロジェクトのCI/CD変数を管理                                                                              |            |       |         |          |                  |           |     ✓      |
| プロジェクトの保護環境を管理                                                                       |            |       |         |          |                  |           |     ✓      |
| プロジェクトの[セキュアファイル](../api/secure_files.md)を管理                                                       |            |       |         |          |                  |           |     ✓      |
| [Terraform](infrastructure/_index.md)ステートを管理                                                          |            |       |         |          |                  |           |     ✓      |
| プロジェクトRunnerをプロジェクトに追加する[^project-ci-maintainers-must-maintainer-2]                                                                |            |       |         |          |                  |           |     ✓      |
| Runnerキャッシュを手動でクリア                                                                                |            |       |         |          |                  |     ✓     |     ✓      |
| プロジェクトでインスタンスRunnerを有効化                                                                          |            |       |         |          |                  |           |     ✓      |
| パイプラインスケジュールを作成する[^developers-branches-where]                                                                     |            |       |         |          |                  |     ✓     |     ✓      |
| 自分のパイプラインスケジュールを編集する[^developers-branches-where]                                                                   |            |       |         |          |                  |     ✓     |     ✓      |
| 自分のパイプラインスケジュールを削除                                                                               |            |       |         |          |                  |     ✓     |     ✓      |
| パイプラインスケジュールを手動で実行する[^running-manually-pipeline]                                                               |            |       |         |          |                  |     ✓     |     ✓      |
| パイプラインスケジュールの所有権を取得                                                                        |            |       |         |          |                  |           |     ✓      |
| 他のユーザーのパイプラインスケジュールを削除                                                                           |            |       |         |          |                  |           |     ✓      |

[^existing-artifacts]: 非メンバー: プロジェクトが公開の場合のみ。
    <br>ゲストおよびプランナー: プロジェクトが公開であるか、**プロジェクトベースのパイプラインの表示レベル**が有効になっている場合に限ります。
[^non-members-project]: 非メンバー: プロジェクトが公開されており、**プロジェクトベースのパイプラインの表示レベル**が有効になっている場合のみ。
    <br>ゲストおよびプランナー: **プロジェクトベースのパイプラインの表示レベル**が有効になっている場合に限ります。
[^project-ci-non-members-project]: 非メンバー: プロジェクトが公開されており、**プロジェクトベースのパイプラインの表示レベル**が有効になっており、[`artifacts:public: false`](../ci/yaml/_index.md#artifactspublic)がジョブに設定されていない場合のみ。
    <br>ゲストおよびプランナー: **プロジェクトベースのパイプラインの表示レベル**が有効になっており、`artifacts:public: false`がジョブに設定されていない場合のみ。<br>レポーター: `artifacts:public: false`がジョブに設定されていない場合のみ。<br>`artifacts:public`設定はGitLabのUIとAPIアクセスにのみ影響します。CI/CDジョブトークンは、Runner APIを使用して引き続きアーティファクトにアクセスできます。
[^non-members-guests-planners]: 非メンバー、ゲスト、プランナー: プロジェクトが公開である場合に限ります。
[^mr-pipelines-planners]: 非メンバーおよびゲスト: プロジェクトが公開の場合のみ。
    <br>プランナー: プロジェクトが公開であるか、**プロジェクトベースのパイプラインの表示レベル**が有効になっている場合に限ります。
[^reporters-user-part]: レポーター: ユーザーが[保護環境へのアクセス権を持つグループのメンバー](../ci/environments/protected_environments.md#deployment-only-access-to-protected-environments)である場合のみ。
    <br>デベロッパーとメンテナー: ユーザーが[保護環境へのデプロイを許可されている](../ci/environments/protected_environments.md#protecting-environments)場合に限ります。
[^developers-maintainers-user]: デベロッパーとメンテナー: ユーザーが[保護ブランチへのマージまたはプッシュを許可されている](../ci/pipelines/_index.md#pipeline-security-on-protected-branches)場合に限ります。
[^developers-job-triggered]: デベロッパー: ジョブがユーザーによってトリガーされ、保護されていないブランチで実行される場合に限ります。
[^cancellation-permissions-restricted]: キャンセル権限は、[パイプライン設定で制限できます](../ci/pipelines/settings.md#restrict-roles-that-can-cancel-pipelines-or-jobs)。
[^maintainers-must-maintainer]: メンテナー: Runnerに関連付けられたプロジェクトに対してメンテナーロールを持っている必要があります。
[^project-ci-maintainers-must-maintainer]: メンテナー: [オーナープロジェクト](../ci/runners/runners_scope.md#project-runner-ownership)（Runnerに関連付けられた最初のプロジェクト）に対してメンテナーロールを持っている必要があります。
[^project-ci-maintainers-must-maintainer-2]: メンテナー: 追加されるプロジェクトと、既にRunnerに関連付けられているプロジェクトの両方に対して、メンテナーロールを持っている必要があります。
[^developers-branches-where]: デベロッパー: ユーザーがマージ権限を持つブランチに対してのみ。保護ブランチの場合、ターゲットブランチに対するマージ権限が必要です。保護タグの場合、ユーザーが保護タグの作成を許可されている必要があります。これらの権限要件は、スケジュールの作成時または編集時に適用され、ブランチ保護ルールが時間の経過とともに変更される可能性があるため、動的にチェックされます。
[^running-manually-pipeline]: 手動で実行する場合、パイプラインはスケジュールのオーナーの権限ではなく、トリガーしたユーザーの権限で実行されます。
[^security-managers-run]: セキュリティマネージャーは、DASTオンデマンドスキャンパイプラインのみを実行できます。
[^developers-maintainers-job]: デベロッパーとメンテナー: ジョブがユーザーによってトリガーされた場合に限ります。
    <br>管理者: 任意のジョブ。インスタンスで[管理者モード](../administration/settings/sign_in_restrictions.md#admin-mode)が有効になっている場合、管理者はセッションで管理者モードをオンにする必要があります。

この表は、特定のロールによってトリガーされたジョブに付与される権限を示しています。

プロジェクトオーナーはリストされているアクションを実行できますが、ソースとLFSを一緒にプッシュすることはできません。ゲストユーザーとレポーターロールのメンバーは、これらのアクションを実行できません。

| アクション                                                    | デベロッパー | メンテナー |
| --------------------------------------------------------- | :-------: | :--------: |
| 現在のプロジェクトからソースとLFSをクローン                 |     ✓     |     ✓      |
| 公開プロジェクトからソースとLFSをクローン                 |     ✓     |     ✓      |
| 内部プロジェクトからソースとLFSをクローンする[^developers-maintainers-triggering]  |     ✓     |     ✓      |
| 非公開プロジェクトからソースとLFSをクローンする[^triggering-user-member]   |     ✓     |     ✓      |
| 現在のプロジェクトからコンテナイメージをプル                |     ✓     |     ✓      |
| 公開プロジェクトからコンテナイメージをプル                |     ✓     |     ✓      |
| 内部プロジェクトからコンテナイメージをプルする[^developers-maintainers-triggering] |     ✓     |     ✓      |
| 非公開プロジェクトからコンテナイメージをプルする[^triggering-user-member]  |     ✓     |     ✓      |
| 現在のプロジェクトにコンテナイメージをプッシュする[^push-container-images]     |     ✓     |     ✓      |

[^developers-maintainers-triggering]: デベロッパーとメンテナー: トリガーしたユーザーが外部ユーザーでない場合に限ります。
[^triggering-user-member]: トリガーユーザーがプロジェクトのメンバーである場合のみ。[`if-not-present`プルポリシーでのプライベートDockerイメージの使用](https://docs.gitlab.com/runner/security/#usage-of-private-docker-images-with-if-not-present-pull-policy)も参照してください。
[^push-container-images]: コンテナイメージを他のプロジェクトにプッシュすることはできません。

### プロジェクトコンプライアンス {#project-compliance}

コンプライアンスセンター、監査イベント、コンプライアンスフレームワーク、ライセンスなどを含む、[コンプライアンス](compliance/_index.md)機能のプロジェクト権限。

| アクション                                                                                                          | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [MR内の許可されたライセンスと拒否されたライセンス](compliance/license_scanning_of_cyclonedx_files/_index.md)を表示する[^project-compliance-guest-role-limited] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [監査イベント](compliance/audit_events.md)を表示する[^project-compliance-users-view-events]                                                    |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [依存関係リスト](application_security/dependency_list/_index.md)のライセンスを表示                              |       |         |          |        ✓         |     ✓     |     ✓      |   ✓   |
| [コンプライアンスセンター](compliance/compliance_center/_index.md)を表示                                                |       |         |          |        ✓         |           |            |   ✓   |
| [監査ストリーム](compliance/audit_event_streaming.md)を管理                                                     |       |         |          |                  |           |            |   ✓   |

[^project-compliance-guest-role-limited]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)は、プロジェクトが内部であっても、レポーター、デベロッパー、メンテナー、またはオーナーロールを持っている必要があります。GitLab.comでゲストロールを持つユーザーは、内部の表示レベルが利用できないため、公開プロジェクトでのみこのアクションを実行できます。
[^project-compliance-users-view-events]: ユーザーは、自分のアクションに基づくイベントのみを表示できます。詳細については、[前提条件](compliance/audit_events.md#prerequisites)を参照してください。

### プロジェクトGitLab Duo {#project-gitlab-duo}

[GitLab Duo](gitlab_duo/_index.md)のプロジェクト権限:

| アクション                                                                               | 非メンバー | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------------ | :--------: | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| GitLab Duoの機能を使用する[^code-suggestions-requires]                                                 |            |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [GitLab Duo機能の可用性](gitlab_duo/turn_on_off.md#for-a-project)を設定 |            |       |         |          |                  |           |     ✓      |   ✓   |

[^code-suggestions-requires]: コード提案では、[ユーザーがGitLab Duoアドオンにアクセスするためのシートが割り当て済みである](../subscriptions/subscription-add-ons.md#assign-gitlab-duo-seats)必要があります。

### プロジェクトマージリクエスト {#project-merge-requests}

[マージリクエスト](project/merge_requests/_index.md)のプロジェクト権限:

| アクション                                                                                    | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ----------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| マージリクエストを[表示する](project/merge_requests/_index.md#view-merge-requests)[^project-merge-guest-role-limited] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| マージリクエストとコメントを[検索](search/_index.md)する[^project-merge-guest-role-limited]           |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| マージリクエストを[承認](project/merge_requests/approvals/_index.md)する[^approval-planner-reporter]         |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 内部ノートを追加する[^project-merge-planner-members-only]                                    |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コメントと提案を追加する[^project-merge-planner-members-only]                          |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| **コメント**を使用して[レビューを送信する](project/merge_requests/reviews/_index.md#submit-a-review)[^project-merge-guest-role-limited] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| **変更の要求**を使用して[レビューを送信する](project/merge_requests/reviews/_index.md#submit-a-review)[^approval-planner-reporter] |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [スニペット](snippets.md)を作成                                                            |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [マージリクエスト](project/merge_requests/creating_merge_requests.md)を作成する[^external-contributions]    |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| マージリクエストの詳細を更新する[^project-merge-external-contributions]                                                 |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [マージリクエストの設定](project/merge_requests/approvals/settings.md)を管理             |       |         |          |                  |           |     ✓      |   ✓   |
| [マージリクエスト承認ルール](project/merge_requests/approvals/rules.md)を管理          |       |         |          |                  |           |     ✓      |   ✓   |
| マージリクエストを削除                                                                      |       |         |          |                  |           |            |   ✓   |

[^project-merge-guest-role-limited]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)には、プロジェクトが内部であっても、明示的なアクセス権（少なくとも**プランナー**ロール）を付与する必要があります。GitLab.comのゲストロールのユーザーは、内部表示レベルを利用できないため、公開プロジェクトでのみこのアクションを実行できます。[マージリクエスト](public_access.md#change-the-visibility-of-individual-features-in-a-project)が**プロジェクトメンバーのみ**に設定されている場合、ゲストまたはプランナーロールを持つユーザーはこのアクションを実行できません。
[^approval-planner-reporter]: プランナーロールおよびレポーターロールによる承認は、[プロジェクトで有効になっている](project/merge_requests/approvals/rules.md#enable-approval-permissions-for-additional-users)場合にのみ利用可能です。[マージリクエスト](public_access.md#change-the-visibility-of-individual-features-in-a-project)が**プロジェクトメンバーのみ**に設定されている場合、プランナーロールを持つユーザーは承認できません。
[^project-merge-planner-members-only]: [マージリクエスト](public_access.md#change-the-visibility-of-individual-features-in-a-project)が**プロジェクトメンバーのみ**に設定されている場合、プランナーロールを持つユーザーはこのアクションを実行できません。
[^external-contributions]: 外部メンバーからのコントリビュートを受け入れるプロジェクトでは、ユーザーは自分のマージリクエストを作成、編集、およびクローズできます。**非公開**プロジェクトの場合、ゲストロールは対象外です。これは、ゲストロールを持つユーザーは[非公開プロジェクトをクローンできない](public_access.md#private-projects-and-groups)ためです。**内部**プロジェクトの場合、[内部プロジェクトをクローンできる](public_access.md#internal-projects-and-groups)ため、プロジェクトへの読み取り専用アクセス権を持つユーザーが含まれます。
[^project-merge-external-contributions]: 外部メンバーからのコントリビュートを受け入れるプロジェクトでは、ユーザーは自分のマージリクエストを作成、編集、およびクローズできます。ただし、担当者、レビュアー、ラベル、マイルストーンなど、一部のフィールドは編集できません。

### プロジェクトモデルレジストリと実験 {#project-model-registry-and-experiments}

[モデルレジストリ](project/ml/model_registry/_index.md)と[モデル実験](project/ml/experiment_tracking/_index.md)のプロジェクト権限。

| アクション                                                                          | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [モデルとバージョン](project/ml/model_registry/_index.md)を表示する[^non-members-view]    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [モデル実験](project/ml/experiment_tracking/_index.md)を表示する[^project-model-non-members-view] |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| モデル、バージョン、アーティファクトを作成する[^upload-download-artifacts]                             |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| モデル、バージョン、およびアーティファクトを編集                                            |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| モデル、バージョン、およびアーティファクトを削除                                          |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 実験と候補を作成                                               |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 実験と候補を編集                                                 |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 実験と候補を削除                                               |       |         |          |                  |     ✓     |     ✓      |   ✓   |

[^non-members-view]: デフォルトでは、非メンバーは公開プロジェクトのモデルとバージョンを表示できます。内部プロジェクトおよび非公開プロジェクトでは、デフォルトではメンバーのみが表示できます。機能が**アクセス権を持つすべてのユーザー**に設定されている場合、ログイン済みのユーザーは内部プロジェクトでそれらを表示できます。
[^project-model-non-members-view]: デフォルトでは、非メンバーは公開プロジェクトのモデル実験を表示できます。内部プロジェクトおよび非公開プロジェクトでは、デフォルトではメンバーのみが表示できます。機能が**アクセス権を持つすべてのユーザー**に設定されている場合、ログイン済みのユーザーは内部プロジェクトでそれらを表示できます。
[^upload-download-artifacts]: パッケージレジストリAPIを使用して、アーティファクトをアップロードおよびダウンロードすることもできます。これには別の権限セットが使用されます。

### プロジェクトモニタリング {#project-monitoring}

[エラートラッキング](../operations/error_tracking.md)や[インシデント管理](../operations/incident_management/_index.md)などのモニタリングのプロジェクト権限:

| アクション                                                                                                              | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| [インシデント](../operations/incident_management/incidents.md)を表示                                                  |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデント管理](../operations/incident_management/_index.md)アラートを割り当て                                  |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデント管理](../operations/incident_management/_index.md)のオンコールローテーションに参加              |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [アラート](../operations/incident_management/alerts.md)を表示                                                          |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [エラートラッキング](../operations/error_tracking.md)リストを表示                                                         |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [エスカレーションポリシー](../operations/incident_management/escalation_policies.md)を表示                                |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [オンコールスケジュール](../operations/incident_management/oncall_schedules.md)を表示                                     |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデント](../operations/incident_management/incidents.md)を作成                                                   |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデントメトリクス画像](../operations/incident_management/incidents.md#metrics)を管理する                             |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [アラートステータス](../operations/incident_management/alerts.md#change-an-alerts-status)を変更                          |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデントの重大度](../operations/incident_management/manage_incidents.md#change-severity)を変更                   |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [インシデントのエスカレーションステータス](../operations/incident_management/manage_incidents.md#change-status)を変更            |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [インシデントのエスカレーションポリシー](../operations/incident_management/manage_incidents.md#change-escalation-policy)を変更 |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [エラーステータス](../operations/error_tracking.md)を変更する                                                              |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [エラートラッキング](../operations/error_tracking.md)を管理                                                            |       |         |          |                  |           |     ✓      |   ✓   |
| [エスカレーションポリシー](../operations/incident_management/escalation_policies.md)を管理                              |       |         |          |                  |           |     ✓      |   ✓   |
| [オンコールスケジュール](../operations/incident_management/oncall_schedules.md)を管理                                   |       |         |          |                  |           |     ✓      |   ✓   |

### プロジェクトパッケージとレジストリ {#project-packages-and-registries}

[コンテナレジストリ](packages/_index.md)のプロジェクト権限:

| アクション                                                                                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------------------------------------ | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| コンテナレジストリのイメージをプルする[^viewing-container-registry]                                                      |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コンテナレジストリイメージをプッシュ                                                                   |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| コンテナレジストリイメージを削除                                                                 |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| クリーンアップポリシーを管理                                                                          |       |         |          |                  |           |     ✓      |   ✓   |
| [タグ保護](packages/container_registry/protected_container_tags.md)ルールを作成           |       |         |          |                  |           |     ✓      |   ✓   |
| [イミュータブルタグ保護](packages/container_registry/immutable_container_tags.md)ルールを作成 |       |         |          |                  |           |            |   ✓   |

[^viewing-container-registry]: コンテナレジストリの表示およびイメージのプルは、[コンテナレジストリの表示レベル権限](packages/container_registry/_index.md#container-registry-visibility-permissions)によって制御されます。ゲストロールには、非公開プロジェクトでの表示またはプルの権限がありません。

[パッケージレジストリ](packages/_index.md)のプロジェクト権限:

| アクション                                  | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| パッケージをプルする[^project-packages-guest-role-limited]              |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| パッケージを公開                        |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| パッケージを削除                         |       |         |          |                  |           |     ✓      |   ✓   |
| パッケージに関連付けられたファイルを削除  |       |         |          |                  |           |     ✓      |   ✓   |

[^project-packages-guest-role-limited]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)には、プロジェクトが内部であっても、明示的なアクセス権（少なくとも**レポーター**ロール）を付与する必要があります。GitLab.comのゲストロールのユーザーは、内部表示レベルを利用できないため、公開プロジェクトでのみこのアクションを実行できます。

### プロジェクト計画 {#project-planning}

[イシュー](project/issues/_index.md)のプロジェクト権限:

| アクション                                                                            | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| イシューを表示                                                                       |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューとコメントを[検索](search/_index.md)                                    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューを作成                                                                     |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [非公開イシュー](project/issues/confidential_issues.md)を表示                 |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 非公開イシューとコメントを[検索](search/_index.md)          |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| メタデータやアイテムのロックを含め、イシューを編集する[^metadata-includes-labels] |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシュー上のスレッドを解決する[^project-planning-resolve-threads] |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 内部メモを追加                                                                |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューをクローズおよび再オープンする[^guest-users-close]                                              |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [設計管理](project/issues/design_management.md)ファイルを管理             |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [イシューボード](project/issue_board.md)を管理                                     |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [マイルストーン](project/milestones/_index.md)を管理                                 |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| マイルストーンを[検索](search/_index.md)                                             |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [要件](project/requirements/_index.md)をアーカイブまたは再オープンする[^guest-users-archive]     |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [要件](project/requirements/_index.md)を作成または編集する[^guest-authored-items]        |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [要件](project/requirements/_index.md)をインポートまたはエクスポート                   |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [テストケース](../ci/test_cases/_index.md)をアーカイブ                                  |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [テストケース](../ci/test_cases/_index.md)を作成                                   |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [テストケース](../ci/test_cases/_index.md)を移動                                     |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [テストケース](../ci/test_cases/_index.md)を再開                                   |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューをCSVファイルから[インポート](project/issues/csv_import.md)                     |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューをCSVファイルに[エクスポート](project/issues/csv_export.md)                       |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューを削除する[^project-planning-users-who-don]                                                        |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| [機能フラグ](../operations/feature_flags.md)を管理                            |       |         |          |                  |     ✓     |     ✓      |   ✓   |

[^metadata-includes-labels]: メタデータには、ラベル、担当者、マイルストーン、エピック、ウェイト、非公開設定、タイムトラッキングなどが含まれます。ゲストユーザーは、イシューの作成時にのみメタデータを設定できます。既存のイシューのメタデータは変更できません。ゲストユーザーは、自分が作成した、または自分に割り当てられたイシューのタイトルと説明を変更できます。
[^guest-users-close]: ゲストユーザーは、自分が作成した、または自分に割り当てられたイシューをクローズおよび再オープンできます。
[^guest-users-archive]: ゲストユーザーは、自分が作成した、または自分に割り当てられたイシューをアーカイブおよび再オープンできます。
[^guest-authored-items]: ゲストユーザーは、自分が作成した、または自分に割り当てられたタイトルと説明を変更できます。
[^project-planning-users-who-don]: プランナーまたはオーナーロールを持たないユーザーは、自分が作成したイシューのみを削除できます。
[^project-planning-resolve-threads]: ユーザーは、自分が開始したスレッドと、自分が作成したイシュー上のスレッドを解決できます。

[タスク](tasks.md)のプロジェクト権限:

| アクション                                                                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| タスクを表示                                                                       |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| タスクを[検索](search/_index.md)                                                 |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| タスクを作成                                                                     |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| メタデータやアイテムのロックを含め、タスクを編集する[^project-planning-guest-authored-items] |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| タスク上のスレッドを解決する[^project-planning-resolve-threads-tasks] |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| リンクされたアイテムを追加                                                                |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 別のアイテムタイプに変換                                                     |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| イシューから削除                                                                |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 内部メモを追加                                                                |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| タスクを削除する[^project-planning-users-who-don-2]                                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |

[^project-planning-guest-authored-items]: ゲストユーザーは、自分が作成した、または自分に割り当てられたタイトルと説明を変更できます。
[^project-planning-users-who-don-2]: プランナーまたはオーナーロールを持たないユーザーは、自分が作成したタスクのみを削除できます。
[^project-planning-resolve-threads-tasks]: ユーザーは、自分が開始したスレッドと、自分が作成したタスク上のスレッドを解決できます。

[OKR](okrs.md)のプロジェクト権限:

| アクション                                                             | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ------------------------------------------------------------------ | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| OKRを表示                                                          |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| OKRを[検索](search/_index.md)                                    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| OKRを作成                                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| メタデータやアイテムのロックを含め、OKRを編集する                     |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| OKR上のスレッドを解決する[^project-planning-resolve-threads-okrs] |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 子OKRを追加                                                    |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| リンクされたアイテムを追加                                                  |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 別のアイテムタイプに変換                                       |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| OKRを編集                                                          |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| OKRの非公開設定を変更                                      |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| 内部メモを追加                                                  |       |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |

[^project-planning-resolve-threads-okrs]: ユーザーは、自分が開始したスレッドと、自分が作成したOKR上のスレッドを解決できます。

[Wiki](project/wiki/_index.md)のプロジェクト権限:

| アクション                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| -------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| Wikiを表示                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| Wikiを[検索](search/_index.md) |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| Wikiページを作成                |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |
| Wikiページを編集                  |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |
| Wikiページを削除                |       |    ✓    |          |                  |     ✓     |     ✓      |   ✓   |

### プロジェクトリポジトリ {#project-repositories}

[リポジトリ](project/repository/_index.md)機能（ソースコード、ブランチ、プッシュルールなど）のプロジェクト権限:

| アクション                                                                | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| --------------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| プロジェクトコードを表示する[^project-repositories-guest-role-limited]                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| プロジェクトコードを[検索](search/_index.md)する[^project-repositories-guest-role-limited]                  |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コミットとコメントを[検索](search/_index.md)する[^project-repositories-guest-role-limited]          |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| プロジェクトコードをプルする[^branch-protected-depends]                                        |   ✓   |    ✓    |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コミットステータスを表示                                                    |       |         |    ✓     |        ✓         |     ✓     |     ✓      |   ✓   |
| コミットステータスを作成する[^project-repositories-guest-role-limited-2]                                     |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| コミットステータスを更新する[^project-repositories-guest-role-limited-2]                                     |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [Gitタグ](project/repository/tags/_index.md)を作成                  |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [Gitタグ](project/repository/tags/_index.md)を削除                  |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 新しい[ブランチ](project/repository/branches/_index.md)を作成          |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 保護されていないブランチにプッシュ                                        |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 保護されていないブランチに強制プッシュ                                  |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| 保護されていないブランチを削除                                         |       |         |          |                  |     ✓     |     ✓      |   ✓   |
| [保護ブランチ](project/repository/branches/protected.md)を管理 |       |         |          |                  |           |     ✓      |   ✓   |
| 保護ブランチにプッシュする[^project-repositories-guest-role-limited-2]                               |       |         |          |                  |           |     ✓      |   ✓   |
| 保護ブランチを削除                                             |       |         |          |                  |           |     ✓      |   ✓   |
| [保護タグ](project/protected_tags.md)を管理                    |       |         |          |                  |           |     ✓      |   ✓   |
| [プッシュルール](project/repository/push_rules.md)を管理                 |       |         |          |                  |           |     ✓      |   ✓   |
| フォーク関係を削除                                              |       |         |          |                  |           |            |   ✓   |
| 保護ブランチに強制プッシュする[^allowed-guest-reporter]                         |       |         |          |                  |           |            |       |

[^project-repositories-guest-role-limited]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)には、プロジェクトが内部であっても、明示的なアクセス権（少なくとも**プランナー**ロール）を付与する必要があります。GitLab.comのゲストロールのユーザーは、内部表示レベルを利用できないため、公開プロジェクトでのみこのアクションを実行できます。管理者（GitLab Self-ManagedまたはGitLab Dedicatedの場合）またはグループオーナー（GitLab.comの場合）がそれらのユーザーに権限を付与した場合、Ultimateライセンスを持つゲストロールのユーザーは非公開リポジトリの内容を表示できます。管理者またはグループオーナーは、APIまたはUIから[カスタムロール](custom_roles/_index.md)を作成し、そのロールをユーザーに割り当てることができます。GitLab 18.7以降では、プランナーロールを持つユーザーは非公開リポジトリの内容を表示できます。
[^branch-protected-depends]: [ブランチが保護されている](project/repository/branches/protected.md)場合、これはデベロッパーとメンテナーに付与されているアクセス権によって異なります。
[^project-repositories-guest-role-limited-2]: GitLab Self-Managedでは、ゲストロールを持つユーザーは、公開および内部プロジェクトでのみこのアクションを実行できます（非公開プロジェクトでは実行できません）。[外部ユーザー](../administration/external_users.md)には、プロジェクトが内部であっても、明示的なアクセス権（少なくとも**レポーター**ロール）を付与する必要があります。GitLab.comのゲストロールのユーザーは、内部表示レベルを利用できないため、公開プロジェクトでのみこのアクションを実行できます。管理者（GitLab Self-ManagedまたはGitLab Dedicatedの場合）またはグループオーナー（GitLab.comの場合）がそれらのユーザーに権限を付与した場合、Ultimateライセンスを持つゲストロールのユーザーは非公開リポジトリの内容を表示できます。管理者またはグループオーナーは、APIまたはUIを通じて[カスタムロール](custom_roles/_index.md)を作成し、そのロールをユーザーに割り当てることができます。
[^allowed-guest-reporter]: ゲスト、レポーター、デベロッパー、メンテナー、またはオーナーには許可されていません。[保護ブランチ](project/repository/branches/protected.md#allow-force-push)を参照してください。

### プロジェクトのSecrets Manager {#project-secrets-manager}

[GitLab Secrets Manager](../ci/secrets/secrets_manager/_index.md)のプロジェクト権限:

| アクション                                                                                      | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
|---------------------------------------------------------------------------------------------|:-----:|:-------:|:--------:|:----------------:|:---------:|:----------:|:-----:|
| Secrets Managerのユーザー権限を表示する                                                       |       |         |          |                  |           | ✓          |   ✓   |
| シークレット一覧からSecrets Managerの設定を開く                                         |       |         |          |                  |           |            |   ✓   |
| シークレットの権限を管理する                                                              |       |         |          |                  |           |            |   ✓   |
| シークレットのメタデータを読み取る[^users-owner-role]、[^users-maintainer-role]、[^users-developer-role] |       |         |          |                  | ✓         | ✓          |   ✓   |
| シークレットを作成および更新する[^users-owner-role]、[^users-maintainer-role]                      |       |         |          |                  |           | ✓          |   ✓   |
| シークレットを作成する（更新権限なし）[^users-owner-role]、[^users-developer-role]      |       |         |          |                  | ✓         |            |   ✓   |
| シークレットを更新する（作成権限なし）[^users-owner-role]                               |       |         |          |                  |           |            |   ✓   |
| シークレットを削除する[^users-owner-role]                                                           |       |         |          |                  |           |            |   ✓   |
| シークレットの値を読み取る[^project-secrets-secret-values]                                           |       |         |          |                  |           |            |       |

[^users-owner-role]: オーナーロールを持つユーザーは、これらの操作を他のロール、特定のユーザー、またはカスタムロールに付与できます。[シークレットの権限を管理する](../ci/secrets/secrets_manager/_index.md#manage-secrets-permissions)を参照してください。
[^users-maintainer-role]: メンテナーロールを持つユーザーは、GitLab 19.4以降で有効化されたSecrets Managerに対して、デフォルトでこの権限を持ちます。オーナーロールを持つユーザーは、メンテナーロールのデフォルト権限を削除または変更できます。
[^users-developer-role]: デベロッパーロールを持つユーザーは、GitLab 19.5以降で有効化されたSecrets Managerに対して、デフォルトでこの権限を持ちます。オーナーロールを持つユーザーは、デベロッパーロールのデフォルト権限を削除または変更できます。
[^project-secrets-secret-values]: シークレットの値をどのロールも読み取ることはできません。CI/CDジョブは、ジョブ認証を通じて値を読み取ります。[外部アプリケーションおよびツール](../ci/secrets/secrets_manager/external-tools.md)は、Secrets Manager APIを通じて値を読み取りますが、これはそのシークレットに対して読み取り権限が付与されている場合に限られます。

### プロジェクトユーザー管理 {#project-user-management}

[ユーザー管理](project/members/_index.md)のプロジェクト権限。

| アクション                                                           | ゲスト | プランナー | レポーター | セキュリティマネージャー | デベロッパー | メンテナー | オーナー |
| ---------------------------------------------------------------- | :---: | :-----: | :------: | :--------------: | :-------: | :--------: | :---: |
| メンバーの2FAステータスを表示                                       |       |         |          |                  |           |     ✓      |   ✓   |
| [プロジェクトメンバー](project/members/_index.md)を管理する[^maintainers-cannot-create] |       |         |          |                  |           |     ✓      |   ✓   |
| プロジェクトをグループと共有（招待）する[^share-group-lock]                 |       |         |          |                  |           |            |   ✓   |

[^maintainers-cannot-create]: メンテナーは、オーナーを作成、降格、または削除することはできず、ユーザーをオーナーロールにプロモートすることもできません。また、オーナーロールへのアクセスリクエストを承認することもできません。
[^share-group-lock]: [グループ共有ロック](project/members/sharing_projects_groups.md#prevent-a-project-from-being-shared-with-groups)が有効になっている場合、プロジェクトを他のグループと共有することはできません。これは、グループ同士の共有には影響しません。

## サブグループの権限 {#subgroup-permissions}

メンバーをサブグループに追加すると、そのメンバーは親グループからメンバーシップと権限レベルを継承します。このモデルにより、親グループのいずれかにメンバーシップを持っていれば、ネストされたグループへのアクセスが許可されます。

詳細については、[サブグループメンバーシップ](group/subgroups/_index.md#subgroup-membership)を参照してください。

## 最小アクセス権を持つユーザー {#users-with-minimal-access}

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- 最小アクセスユーザーは、GitLab 18.9で請求対象外に[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/216727)されました。
- GitLab 18.11で、最小アクセスロールを持つユーザーに対して2FA要件を[適用](https://gitlab.com/gitlab-org/gitlab/-/work_items/534094)するようになりました。

{{< /history >}}

最小アクセスロールを持つユーザーには、次の制限があります:

- トップレベルグループのプロジェクトおよびサブグループに自動的にアクセスすることはできません。オーナーは、これらのユーザーを特定のサブグループおよびプロジェクトに明示的に追加する必要があります。
- ライセンスシートとしてカウントされません（ユーザーがインスタンスまたはGitLab.comのネームスペース内のどこにも他のロールを持っていない場合）。

最小アクセスロールは、グループおよびプロジェクトの権限テーブルにある権限をいずれも付与しません。このロールのみを持つユーザーは、Wiki、イシュー、リポジトリなどのプロジェクト機能を表示できません。これらのユーザーにプロジェクトまたはサブグループへのアクセス権を与えるには、オーナーがゲストロールまたはより上位のロールでユーザーを追加する必要があります。

いずれかのプロジェクトまたはサブグループで、最小アクセスロールを持つユーザーに[請求対象ロール](../subscriptions/manage_seats.md#billable-users)が付与されている場合、そのユーザーは最上位のロールに基づいてライセンスシートを消費します。

[GitLab.comグループのSAML SSO](group/saml_sso/_index.md)で最小アクセスロールを使用して、グループ階層内のグループおよびプロジェクトへのアクセスを制御できます。SSOを介してトップレベルグループに自動的に追加されたメンバーのデフォルトロールを最小アクセスに設定できます。

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**設定** > **SAML SSO**を選択します。
1. **デフォルトのメンバーシップロール**ドロップダウンリストから、**最小アクセス**を選択します。
1. **変更を保存**を選択します。

### 最小アクセスユーザーが404エラーを受け取る場合 {#minimal-access-users-receive-404-errors}

[未解決のイシュー](https://gitlab.com/gitlab-org/gitlab/-/issues/267996)があるため、最小アクセスロールを持つユーザーが標準のWeb認証でサインインすると、親グループにアクセスする際に`404`エラーが発生します。

グループSSOでサインインした最小アクセスロールのユーザーは、親グループページではなく、グループダッシュボードにリダイレクトされます。そのダッシュボードに表示されるグループに関する既知の問題については、[イシュー506280](https://gitlab.com/gitlab-org/gitlab/-/issues/506280)および[イシュー507968](https://gitlab.com/gitlab-org/gitlab/-/issues/507968)を参照してください。

`404`エラーを回避するには、親グループ内の任意のプロジェクトまたはサブグループに対して、これらのユーザーにゲスト、プランナー、レポーター、セキュリティマネージャー、デベロッパー、メンテナー、またはオーナーのロールを付与してください。ゲストユーザーは、Premiumプランではライセンスシートを消費しますが、Ultimateプランでは消費しません。

## 関連トピック {#related-topics}

- [リポジトリを保護する](project/repository/protect.md)
- [カスタムロール](custom_roles/_index.md)
- [メンバー](project/members/_index.md)
- [保護ブランチ](project/repository/branches/protected.md)の権限のカスタマイズ
- [LDAPユーザー権限](group/access_and_permissions.md#manage-group-memberships-with-ldap)
- [バリューストリーム分析の権限](group/value_stream_analytics/_index.md#access-permissions)
- [プロジェクトエイリアス](project/working_with_projects.md#project-aliases)
- [監査担当者ユーザー](../administration/auditor_users.md)
- [非公開イシュー](project/issues/confidential_issues.md)
- [コンテナレジストリの権限](packages/container_registry/_index.md#container-registry-visibility-permissions)
- [リリースの権限](project/releases/_index.md#release-permissions)
- [読み取り専用ネームスペース](read_only_namespaces.md)
