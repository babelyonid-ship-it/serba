---
stage: Developer Experience
group: Application Lifecycle
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: GitLab 19アップグレードノート
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

このページには、GitLab 19のマイナーバージョンおよびパッチバージョンに関するアップグレード情報が含まれています。以下の条件を考慮して、各手順を確認してください:

- お使いのインストールタイプ。
- 現在のバージョンから移行先バージョンまでのすべてのバージョン。

GitLabと一緒にGitLab Runnerもアップグレードする予定がある場合は、セットアップに影響する可能性がある変更について、GitLab Runnerの[CHANGELOG](https://gitlab.com/gitlab-org/gitlab-runner/blob/main/CHANGELOG.md)を確認してください。

Helmチャートインストールの追加情報については、[Helmチャート10.0アップグレードノート](https://docs.gitlab.com/charts/releases/10_0/)を参照してください。

## 必須アップグレードストップ {#required-upgrade-stops}

インスタンス管理者に予測可能なアップグレードスケジュールを提供するために、必須アップグレードストップは、以下のバージョンで発生します:

- `19.2`
- `19.5`
- `19.8`
- `19.11`

## アップグレードノート参照 {#upgrade-notes-reference}

以下は、マイナーGitLabバージョンごとのアップグレードノートの参照リストです。各リスト項目は、詳細情報が記載されている特定のセクションを指しています。

インストール方法が示された項目（`(Geo)`や`(Linux package)`など）は、その方法にのみ適用されます。その他のすべての項目は、すべてのインストール方法に適用されます。

### 19.7へのアップグレード {#upgrade-to-197}

GitLab 19.7にアップグレードする前に、以下を確認してください:

- [19.7.0] - [セキュリティアドバイザリの同期には新しいホストへのアウトバウンドアクセスが必要](#security-advisory-sync-needs-outbound-access-to-new-hosts)

[GitLab 19.7リリースノート](../../releases/19/gitlab-19-7-released/index.md)と[GitLab 19.7の非推奨および削除](../deprecations.md#gitlab-197)も確認してください。

### 19.6へのアップグレード {#upgrade-to-196}

GitLab 19.6にアップグレードする前に、以下を確認してください:

- [19.6.0] - [アップロードタイプ別のGeoアップロードレプリケーションがデフォルトで有効化](#geo-upload-replication-by-upload-type-enabled-by-default)（Geo）
- [19.6.0] - [GitLab Secrets ManagerのOpenBaoポリシー](#openbao-policy-for-gitlab-secrets-manager)（Linuxパッケージ、Helmチャート）
- [19.6.0] - [NGINXの更新によりカスタムNGINX設定が壊れる可能性がある](#nginx-update-might-break-custom-nginx-configuration)（Linuxパッケージ、Docker）
- [19.6.0] - [Geoセカンダリサイトが同期済みファイルの場所を保存](#geo-secondary-sites-store-the-location-of-synced-files)（Geo）
- [19.6.0] - [マルチノードインストールにおけるService Ping内部APIシークレット](#service-ping-internal-api-secret-on-multi-node-installations)（Linuxパッケージ）
- [19.6.0] - [新しいレート制限とリソース制限がデフォルトで有効化](#new-rate-limits-and-resource-limits-enabled-by-default)
- [19.6.0 - 19.6.1] - [`DropAiEventsCounts`移行がアップグレード中に失敗](#dropaieventscounts-migration-fails-during-upgrade)

[GitLab 19.6リリースノート](../../releases/19/gitlab-19-6-released/index.md)と[GitLab 19.6の非推奨および削除](../deprecations.md#gitlab-196)も確認してください。

### 19.5へのアップグレード {#upgrade-to-195}

> [!note]
> 必須アップグレード停止ポイントです。それ以降のバージョンにアップグレードする前に、このバージョンにアップグレードする必要があります。[必須アップグレード停止ポイント](../upgrade_paths.md#required-upgrade-stops)を参照してください。

GitLab 19.5にアップグレードする前に、以下を確認してください:

- [19.5.0] - [KubernetesエージェントのアドレスがデフォルトでネイティブgRPCに](#agent-for-kubernetes-address-defaults-to-native-grpc)（Linuxパッケージ、Helmチャート）
- [19.5.0] - [Duo Agent Platformのチェックポイント移行](#duo-agent-platform-checkpoint-migration)
- [19.5.0] - [アップロードタイプ別のGeoアップロードチェックサム処理がデフォルトで有効化](#geo-upload-checksumming-by-upload-type-enabled-by-default)（Geo）

[GitLab 19.5リリースノート](../../releases/19/gitlab-19-5-released/index.md)と[GitLab 19.5の非推奨および削除](../deprecations.md#gitlab-195)も確認してください。

### 19.4へのアップグレード {#upgrade-to-194}

GitLab 19.4にアップグレードする前に、以下を確認してください:

- [19.4.0] - [GeoのSSHプロキシがデフォルトで有効化](#geo-ssh-proxying-enabled-by-default)
- [19.4.0] - [`SKIP_REPOSITORIES_PATHS`を使用した復元で既存のリポジトリが保持される](#restores-that-use-skip_repositories_paths-keep-existing-repositories)
- [19.4.0] - [信頼されていないグループSAML IDが信頼済みに復元される](#untrusted-group-saml-identities-are-restored-to-trusted)
- [19.4.0 - 19.4.3] - [監査イベントストリーミングジョブがCI/CDジョブトークンリクエストのためにRedisを満杯にする](#audit-event-streaming-jobs-fill-redis-for-cicd-job-token-requests)

[GitLab 19.4リリースノート](../../releases/19/gitlab-19-4-released/index.md)も確認してください。

### 19.3へのアップグレード {#upgrade-to-193}

GitLab 19.3にアップグレードする前に、以下を確認してください:

- [19.3.0 - 19.3.1] - [新しいグループでマージリクエストAPI呼び出しにSHAパラメータが必要](#new-groups-require-sha-parameter-for-merge-requests-api-calls)
- [19.3.0] - [Geo検証の並行処理の制限がグローバル合計として適用](#geo-verification-concurrency-limit-applied-as-a-global-total)
- [19.3.0] - [ドライランモードが`auth.log`へのログ記録を停止](#dry-run-mode-no-longer-logs-to-authlog)
- [19.3.0] - [許可リストに登録されたユーザーからのリクエストに`throttle_user_allowlist`のマークが付かない](#requests-from-allowlisted-users-not-marked-with-throttle_user_allowlist)
- [19.3.0 - 19.3.7] - [監査イベントストリーミングジョブがCI/CDジョブトークンリクエストのためにRedisを満杯にする](#audit-event-streaming-jobs-fill-redis-for-cicd-job-token-requests)

[GitLab 19.3リリースノート](../../releases/19/gitlab-19-3-released/index.md)と[GitLab 19.3の非推奨および削除](../deprecations.md#gitlab-193)も確認してください。

### 19.2へのアップグレード {#upgrade-to-192}

> [!note]
> 必須アップグレード停止ポイントです。それ以降のバージョンにアップグレードする前に、このバージョンにアップグレードする必要があります。[必須アップグレード停止ポイント](../upgrade_paths.md#required-upgrade-stops)を参照してください。

GitLab 19.2にアップグレードする前に、以下を確認してください:

- [19.2.0] - [GitLab Duo Self-Hosted AIゲートウェイURLがアップグレード後にクリアされる](#gitlab-duo-self-hosted-ai-gateway-urls-cleared-after-upgrade)（Linuxパッケージ）
- [19.2.0 - 19.2.5] - [新しいグループでマージリクエストAPI呼び出しにSHAパラメータが必要](#new-groups-require-sha-parameter-for-merge-requests-api-calls)

[GitLab 19.2リリースノート](../../releases/19/gitlab-19-2-released/index.md)と[GitLab 19.2の非推奨および削除](../deprecations.md#gitlab-192)も確認してください。

### 19.0へのアップグレード {#upgrade-to-190}

GitLab 19.0へのアップグレード前に、以下を確認してください:

- [19.0.0 - 19.0.1] - [コンテナレジストリメタデータデータベースがデフォルトでプリファーモードで有効化される](#container-registry-metadata-database-enabled-by-default-in-prefer-mode)（Linuxパッケージ、自己コンパイル）
- [19.0.0] - [コンテナレジストリS3ストレージドライバーがs3_v2に置き換えられる](#container-registry-s3-storage-driver-replaced-by-s3_v2)（Linuxパッケージ、自己コンパイル）
- [19.0.0 - 19.1.0] - [LinuxパッケージRPMインストールにおける孤立した`.agents`および`.claude`ディレクトリ](#orphaned-agents-and-claude-directories-on-linux-package-rpm-installs)（Linuxパッケージ）
- [19.0.0] - [PostgreSQL 17の最小要件](#postgresql-17-minimum-requirement)
- [19.0.0] - [WebhookペイロードのタイムスタンプがISO 8601形式に変更](#webhook-payload-timestamps-changed-to-iso-8601-format)
- [19.0.0] - [Ubuntu 20.04向けLinuxパッケージサポートの終了](#linux-package-support-for-ubuntu-2004-discontinued)（Linuxパッケージ）
- [19.0.0] - [Redis 6サポートの削除](#redis-6-support-removed)（Linuxパッケージ）
- [19.0.0] - [LinuxパッケージからのMattermostの削除](#mattermost-removed-from-the-linux-package)（Linuxパッケージ）
- [19.0.0] - [SUSEディストリビューション向けLinuxパッケージサポートの終了](#linux-package-support-for-suse-distributions-discontinued)（Linuxパッケージ）
- [19.0.0] - [LinuxパッケージおよびGitLab HelmチャートからのSpamcheckの削除](#spamcheck-removed-from-linux-package-and-gitlab-helm-chart)（Linuxパッケージ、Helmチャート）
- [19.0.0] - [NGINX IngressがゲートウェイAPIとEnvoy Gatewayに置き換え](#nginx-ingress-replaced-by-gateway-api-with-envoy-gateway)（Helmチャート）
- [19.0.0] - [バンドルされたPostgreSQL、Redis、MinIOがGitLab Helmチャートから削除](#bundled-postgresql-redis-and-minio-removed-from-gitlab-helm-chart)（Helmチャート）
- [19.0.0 - 19.0.1] - [Geoコンテナリポジトリ同期がOCIイメージインデックスタグをサイレントにスキップする](#geo-container-repository-sync-silently-skips-oci-image-index-tags)（Geo）
- [16.0.0 - 19.0.1] - [Geoデザイン管理レプリケーションでプロジェクトが`nil`の場合に`NoMethodError`が発生する](#geo-design-management-replication-nomethoderror-when-project-is-nil)（Geo）

[GitLab 19.0リリースノート](../../releases/19/gitlab-19-0-released/index.md)と[GitLab 19.0の非推奨および削除](../deprecations.md#gitlab-190)も確認してください。

## アップグレードノート {#upgrade-notes}

GitLab 19に関する特定のアップグレードノート。

### セキュリティアドバイザリの同期には新しいホストへのアウトバウンドアクセスが必要 {#security-advisory-sync-needs-outbound-access-to-new-hosts}

{{< details >}}

- プラン: Ultimate

{{< /details >}}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.7.0以降

GitLab 19.7では、`sync_v3_advisories`機能フラグがデフォルトで有効になっています。インターネットアクセスのあるインスタンスは、`storage.googleapis.com`の代わりにPackage Metadata Database配信サービスからセキュリティアドバイザリをダウンロードするようになります。

インスタンスがアウトバウンドネットワークトラフィックを制限している場合は、アップグレードする前に次へのアクセスを許可してください:

- `pmdb-dist-svc.runway.gitlab.net`
- `852e9d53d0f8adbd9205389356f2303d.r2.cloudflarestorage.com`

マルウェアアドバイザリ（GitLab 19.3以降）とライセンス（GitLab 19.4以降）は、すでに同じホストから同期されています。それらに対してホストを許可していた場合、対応は不要です。

GitLabがこれらのホストに到達できない場合、アドバイザリの同期は失敗します。依存関係スキャン、継続的脆弱性スキャン、およびレジストリ用のコンテナスキャンは、それ以降更新されないアドバイザリデータを使用します。

UIには同期ステータスが表示されません。アップグレード後にステータスを確認するには、[データセットが最後に同期した時刻を確認する](../../user/application_security/detect/package-metadata-database.md#check-when-a-dataset-last-synchronized)を参照してください。

`vendor/package_metadata/advisories`にアドバイザリデータを保持しているオフラインインスタンスは影響を受けません。

詳細については、[Package Metadata Database](../../user/application_security/detect/package-metadata-database.md#instances-with-internet-access)を参照してください。

### アップロードタイプ別のGeoアップロードレプリケーションがデフォルトで有効化 {#geo-upload-replication-by-upload-type-enabled-by-default}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Geo
- 影響を受けるバージョン: 19.6.0

GitLab 19.6では、Geoは、たとえばプロジェクトアップロードやグループアップロードなど、GitLab 19.5で追加されたアップロードデータタイプを通じてアップロードをレプリケートおよび検証します。レガシーアップロードデータタイプの`geo_upload_replication`および`geo_upload_force_primary_checksumming`機能フラグはデフォルトで無効になっています。いずれかのフラグを明示的に設定している場合、新しいデフォルトは適用されません。デフォルトを使用するには、プライマリサイトのRailsコンソールで保存された値を削除します:

```ruby
Feature.remove(:geo_upload_replication)
Feature.remove(:geo_upload_force_primary_checksumming)
```

#### アップグレード前 {#before-you-upgrade}

プライマリサイトがGitLab 19.5で開始されたチェックサム処理を完了するまで待ちます。進捗を確認するには、プライマリサイトの[Railsコンソール](../../administration/operations/rails_console.md#starting-a-rails-console-session)で次のコマンドを実行します:

```ruby
lines = Gitlab::Geo::REPLICATOR_CLASSES.select { |r| r.model < ::Upload }.map do |r|
  name = r.replicable_name.delete_suffix('_upload')
  next format('%-45s disabled', name) unless r.replication_enabled?

  done = r.checksummed_count + r.checksum_failed_count
  total = r.primary_total_count
  format('%-45s %10d / %-10d %s', name, done, total, done == total ? 'done' : 'pending')
end

puts lines
```

すべてのアップロードデータタイプが`done`と表示されたら、チェックサム処理は完了です。あるアップロードデータタイプが`disabled`と表示されている場合、その`geo_<name>_upload_replication`機能フラグはオフになっています。ここで`<name>`は出力内の名前です。Geoは、アップグレード後にそのデータタイプをレプリケートしません。それをレプリケートするには、アップグレード前に機能フラグをオンにしてから、コマンドをもう一度実行します。

チェックサム処理が完了する前にアップグレードした場合でも、データは失われません。セカンダリサイトは、プライマリサイトがチェックサム処理を行うのに合わせて、残りのアップロードを検証します。それまでの間、検証アラートが発生することがあります。計画的なフェイルオーバーの前には、アップロードが検証されるまで待ってください。

#### アップグレード後 {#after-you-upgrade}

各セカンダリサイトでは、Geoが新しいデータタイプ内のすべてのアップロードの追跡を開始します:

- Sidekiqは各アップロードに対して1つの同期ジョブを実行するため、アップロード数に比例してSidekiqジョブが一時的に増加することが予想されます。
- セカンダリサイトでレガシーデータタイプによってすでに検証済みのアップロードは、再度ダウンロードされません。Geoは、それ以外のすべてのアップロードをダウンロードし、チェックサム処理を行います。
- 各アップロードの最初の検証では、プライマリサイトのチェックサムが再利用されます。その後、各再検証では、プライマリサイトの再検証間隔で、両方のサイトでファイルが読み取られます。

その他の変更点:

- **Geoサイト**ページには、各サイトに対して1つの**アップロード**行が表示され、展開して各アップロードデータタイプを表示できます。セカンダリサイトでは、進捗は0%から始まり、アップロードが同期するにつれて増加します。
- [Geoサイトのステータス](../../api/geo_sites.md#retrieve-a-geo-site-status)、`gitlab:geo:status` Rakeタスク、および[Prometheus](../../administration/monitoring/prometheus/gitlab_metrics.md#geo-metrics)では、`uploads_*`フィールドと`geo_uploads_*`メトリクスがすべてのアップロードデータタイプの合計を報告するため、既存のダッシュボードとアラートは引き続き機能します。`<name>_uploads_*`フィールドと`geo_<name>_uploads_*`メトリクスは、それぞれのアップロードデータタイプを報告します。
- 各サイトの**アップロード**レプリケーション詳細ページと、**データ管理**内の**アップロード**ページには、各アップロードデータタイプへのリンク付きで一覧が表示されます。
- GraphQL APIでは、[`uploadRegistries`](../../api/graphql/reference/objects.md#geonode)フィールドがすべてのアップロードデータタイプのレジストリを返します:
  - 各レジストリの`id`は、`fileId`と同じ値であるアップロードIDに変わります。アップグレード前に保存されたレジストリIDは、もはや同じアップロードと一致しません。
  - 実験的な`geoRegistriesUpdate`および`geoRegistriesBulkUpdate`ミューテーションは、`UPLOAD_REGISTRY`に対してエラーを返します。代わりに、`PROJECT_UPLOAD_REGISTRY`のような各アップロードデータタイプのレジストリクラスを使用してください。

レガシーアップロードデータタイプに戻すには、[両方の機能フラグを有効にします](../../administration/feature_flags/_index.md#how-to-enable-and-disable-features-behind-flags):

```ruby
Feature.enable(:geo_upload_replication)
Feature.enable(:geo_upload_force_primary_checksumming)
```

その後、セカンダリサイトはレガシーデータタイプを再開し、フラグが無効になっていた間に作成されたアップロードに追いつきます。

### GitLab Secrets ManagerのOpenBaoポリシー {#openbao-policy-for-gitlab-secrets-manager}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Linuxパッケージ、Helmチャート
- 影響を受けるバージョン: 19.6.0以降

GitLab 19.6には、制限された`secrets_manager` OpenBaoポリシーが含まれています。このポリシーは、GitLabがシークレットマネージャーをプロビジョニングする際にOpenBaoで実行できる操作を制御します。制限されたポリシーは、GitLabが使用するパスへのアクセスのみを許可します。OpenBaoは初めて初期化するときにのみポリシーを作成するため、GitLabをアップグレードしても既存のOpenBaoインストールのポリシーは変更されません。

アップグレード後、`gitlab:secrets_management:openbao:secrets_manager_policy:update` Rakeタスクを使用して制限されたポリシーを適用してください。詳細については、[GitLabのOpenBaoポリシーを更新する](../../administration/secrets_manager/maintenance.md#update-the-openbao-policy-for-gitlab)を参照してください。

### NGINXの更新によりカスタムNGINX設定が壊れる可能性がある {#nginx-update-might-break-custom-nginx-configuration}

- 対象: Linuxパッケージ、Docker
- 影響を受けるバージョン: 19.6.0以降

GitLab 19.6は、Linuxパッケージにバンドルされているnginxのバージョンを1.31.4から1.31.7に更新します。この更新により、5つのセキュリティ問題が修正されます: CVE-2026-15176、CVE-2026-93479、CVE-2026-95101、CVE-2026-97629、およびCVE-2026-97205。

Linuxパッケージが生成するNGINX設定は、これらの変更の影響を受けません。以下の場合にのみ影響を受けます:

- たとえば`nginx['custom_gitlab_server_config']`や`nginx['custom_nginx_config']`を使用して、独自のNGINX設定を追加した場合。
- 手書きのNGINX設定ファイルを使用している場合。

カスタマイズされた設定を壊す可能性がある2つの変更:

- NGINXは、サイズ0のバッファを拒否するようになりました。`*_buffer_size`ディレクティブを`0`に設定すること（たとえば`proxy_buffer_size 0;`）は、設定エラーになりました。NGINX 1.31.4はこれを受け入れていましたが、サイズ0のバッファは実際には機能していませんでした。NGINX 1.31.7はこの設定を拒否し、`nginx -t`はエラーを報告します。この問題を修正するには、ディレクティブを削除するか、正の値に設定する必要があります。
- NGINXは、IPアドレスによる証明書の検証をより厳格に行うようになりました。`proxy_ssl_verify`が`on`で、`proxy_pass`または`proxy_ssl_name`がIPアドレスを使用している場合、NGINXは証明書をIPサブジェクト代替名（SAN）エントリとのみ照合するようになりました。IPアドレスがコモンネームまたはDNS SANにのみ含まれている証明書は、以前は検証に合格していましたが、今後は検証に失敗します。NGINXは、これらの証明書に対して`502`エラーを返します。IP SANを含む証明書は、現在は検証に合格します。Linuxパッケージは`proxy_ssl_verify`をオンにしません。この問題を修正するには、バックエンド証明書にIPアドレスをIP SANとして追加するか、証明書と一致するホスト名を`proxy_ssl_name`で使用する必要があります。

アップグレード前:

1. インスタンスがいずれかの設定を使用しているかどうかを確認します。たとえば、レンダリングされたNGINX設定を検索します:

   ```shell
   sudo grep -rnE '_buffer_size[[:space:]]+0[[:space:]]*;|proxy_ssl_verify[[:space:]]+on' /var/opt/gitlab/nginx/conf/
   ```

1. `custom_nginx_config`でインクルードしている追加のNGINX設定ファイルを確認します。
1. アップグレードの影響を受ける設定を見つけた場合は、設定に必要な変更を加えてください。

アップグレード後:

1. `sudo gitlab-ctl reconfigure`を実行します。
1. `sudo gitlab-ctl status nginx`を実行してNGINXが実行されていることを確認します。

Helmチャートは、Linuxパッケージにバンドルされているnginxを使用しないため、この変更はGitLab Helmチャートには影響しません。

### Geoセカンダリサイトが同期済みファイルの場所を保存 {#geo-secondary-sites-store-the-location-of-synced-files}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Geo
- 影響を受けるバージョン: 19.6.0

GitLab 19.6以降、Geoセカンダリサイトは、同期する各ファイルの場所を保存します。アップグレード後、各セカンダリサイトのバックグラウンドジョブが、以前に同期されたファイルの場所を保存します。これらのジョブは、各データタイプを一度だけ処理した後、停止します。

これらのジョブはGitLabデータベースを読み取り、Geo追跡データベースに書き込みますが、ファイルの読み取りや転送は行いません。これらは、ファイル同期ジョブに加えて、一度に最大で{{< ui text="ファイルの同期並列処理制限" >}}の半分まで実行されます。ジョブの実行中にセカンダリサイトのデータベース負荷が高すぎる場合は、その制限を下げることができます。詳細については、[Geoのチューニング](../../administration/geo/replication/tuning.md#changing-the-syncverification-concurrency-values)を参照してください。

### マルチノードインストールにおけるService Ping内部APIシークレット {#service-ping-internal-api-secret-on-multi-node-installations}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.6.0以降

GitLab 19.6では、`gitlab_rails['service_ping_secret']`が`/etc/gitlab/gitlab.rb`に設定されていない場合、`gitlab-ctl reconfigure`はService Ping内部API用の共有シークレットを生成します。シークレットは`/etc/gitlab/gitlab-secrets.json`に保存され、`/var/opt/gitlab/gitlab-rails/etc/gitlab_service_ping_secret`に書き込まれます。Service Pingエクスポーターなど、インスタンスに代わってService Pingを報告するサービスは、このシークレットで認証します。

マルチノードインストールでは、PumaまたはSidekiqを実行する各ノードが、19.6でそのノードを初めて再設定するときに、独自のシークレットを生成します。シークレットはすべてのノードで同じである必要があります。そうでない場合、リクエストを受け取ったノードが異なるシークレットを持っていると、Service Ping内部APIへのリクエストは`401 Unauthorized`で失敗します。保存されているデータはこのシークレットに依存しないため、不一致があっても既存のデータには影響しません。

Helmチャートのインストールは、チャートがすべてのPodで共有する1つのKubernetes Secretを生成するため、影響を受けません。

すべてのノードに同じシークレットを与えるには、アップグレード前にシークレットを設定するか、アップグレード後にシークレットを修復します。シークレットファイルが変更されると、再設定によりPumaとSidekiqが再起動するため、別途再起動する必要はありません。後でシークレットをローテーションするには、[Service Ping内部APIシークレットの設定またはローテーション](../../administration/settings/usage_statistics.md#set-or-rotate-the-service-ping-internal-api-secret)を参照してください。

#### アップグレード前にシークレットを設定する {#set-the-secret-before-you-upgrade}

アップグレード前に、PumaまたはSidekiqを実行しているすべてのノードで:

1. `/etc/gitlab/gitlab.rb`を編集し、すべてのノードで同じ値を設定します。値はBase64エンコードされた32バイトの文字列である必要があります。たとえば、`openssl rand -base64 32`の出力を使用します:

   ```ruby
   gitlab_rails['service_ping_secret'] = '<base64-encoded 32-byte value>'
   ```

1. 通常どおりノードをアップグレードします。

#### アップグレード後にシークレットを修復する {#repair-the-secret-after-the-upgrade}

すでにすべてのノードをアップグレードしていて、シークレットが異なる場合:

1. PumaまたはSidekiqを実行しているノードの1つを基準ノードとして選択します。
1. PumaまたはSidekiqを実行している他のすべてのノードで、既存の設定をバックアップします:

   ```shell
   sudo gitlab-ctl backup-etc
   ```

1. 基準ノードから他のすべてのノードに`/etc/gitlab/gitlab-secrets.json`をコピーし、同じ名前のファイルを置き換えます。
1. ファイルを受け取ったすべてのノードを再設定します:

   ```shell
   sudo gitlab-ctl reconfigure
   ```

### 新しいレート制限とリソース制限がデフォルトで有効化 {#new-rate-limits-and-resource-limits-enabled-by-default}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.6.0以降

GitLab 19.6は、インスタンスを保護する制限を追加または厳格化します。アップグレード後、以下のような事象が発生する可能性があります:

- REST APIリクエストが`429 Too Many Requests`で拒否される。
- GraphQLリクエストがレスポンスでエラーを返す。
- パイプラインの作成が失敗し、理由がパイプラインに表示される。

#### 変更可能なレート制限 {#rate-limits-you-can-change}

これらの制限は、[アプリケーション設定API](../../api/settings.md)で変更できます。一部は{{< ui text="管理者" >}} > {{< ui text="設定" >}} > {{< ui text="ネットワーク" >}}にもあります。制限をオフにするには、`0`に設定します。

| 制限 | 設定 | デフォルト | 変更方法 |
|-------|---------|---------|--------------------|
| REST APIとGraphQLを通じたリポジトリファイルブレイム（ユーザーおよびプロジェクトごと） | `project_repositories_blame_limit` | 400リクエスト/分 | アプリケーション設定API |
| 認証されていないリクエストに対するリポジトリファイルブレイム（IPアドレスごと） | `project_repositories_blame_unauthenticated_limit` | 400リクエスト/分 | アプリケーション設定API |
| メンバー削除（ユーザーおよびグループごと）。課金対象メンバーも含まれるようになりました。 | `members_delete_limit` | 60リクエスト/分 | 管理者エリアまたはアプリケーション設定API |
| コメント作成（ユーザーごと）。レビューを送信するとき、ドラフトノートAPIを通じて`publish_review`で承認するとき、または`/submit_review`や`/approve`で公開される各ドラフトコメントも含まれるようになりました。 | `notes_create_limit` | 300リクエスト/分 | 管理者エリアまたはアプリケーション設定API |

#### 機能フラグでオフにできる制限 {#limits-you-can-turn-off-with-a-feature-flag}

これらの制限のいずれかをオフにするには、[Railsコンソールセッション](../../administration/operations/rails_console.md)を開始し、`Feature.disable(:<flag_name>)`を実行します。再度オンにするには、`Feature.enable(:<flag_name>)`を実行します。

| 制限 | デフォルト | 制限に達したとき | 機能フラグ |
|-------|---------|---------------------------|--------------|
| パイプライン作成時のジョブ`rules`の評価時間 | 900秒 | パイプラインは`Pipeline creation timed out while evaluating rules`で失敗します。 | `ci_pipeline_seed_timeout` |
| 依存関係スキャンSBOMスキャン再利用リクエスト（プロジェクトごと）（Ultimate） | 12,000リクエスト/時 | `429 Too Many Requests`。依存関係スキャンアナライザー2.5.27以降は、このレスポンスを処理します。オフライン環境でアナライザーイメージをミラーリングしている場合は、2.5.27以降に更新してください。更新しないと、スキャンジョブが失敗する可能性があります。 | `sbom_scan_reuse_limits` |
| 作業アイテムの一括編集（ユーザーごと） | 30リクエスト/分 | GraphQLエラー、またはイシューとエピックの一覧での一括編集に対する`429 Too Many Requests`。 | `work_item_bulk_update_rate_limit` |
| 階層内での作業アイテムとエピックの並べ替え（ユーザーごと） | 120リクエスト/分 | GraphQLエラー。 | `work_item_hierarchy_reorder_rate_limit` |

ジョブの`rules`タイムアウトは、`GITLAB_CI_PIPELINE_SEED_TIMEOUT_SECONDS` [環境変数](../../administration/environment_variables.md)でも1～1800秒の範囲で変更できます。

#### パイプライン変数サイズチェック {#pipeline-variable-size-checks}

通常のパイプラインは、これらの制限を下回ります。これらのチェックはインスタンスを保護するためのものなので、オフにしないでください。

- API、トリガートークン、または{{< ui text="新しいパイプライン" >}}を通じてパイプラインが作成されるときに渡される変数は、合計10MiBに制限されます。以前は、GitLabはこのサイズを超える変数を黙って破棄していました。現在では、パイプラインは`Failed to build pipeline variables: total size exceeds the limit of 10 MiB`で失敗します。パイプラインスケジュールおよび`.gitlab-ci.yml`からの変数は、この制限にはカウントされません。
- 変数展開により、ジョブに最大10MiBが追加されることがあります。それを超えると、パイプラインは`<job name>: expanded variables exceed the limit of 10 MiB at variable <name>`で失敗します。

#### その他の新しい制限 {#other-new-limits}

注記がない限り、これらの制限をオフにすることはできません:

- AIカタログ: 各アイテムは最大1,000バージョンを保持し、GitLabは制限に達すると新しいバージョンを拒否します。`versions` GraphQLフィールドは、リクエストごとに1つのアイテムのバージョンを、1ページあたり最大20件まで返します。アイテムの有効化と無効化は、ユーザーごとに1分間に30リクエストまでに別々に制限されています。
- AIガバナンス: 各エージェントのセッション数は1,000で止まり、`1,000+`と表示されます。セッション一覧は、`sessionStartedBefore`を設定しない限り、現在までの最大180日間をカバーします。
- 分析: 貢献度分析のJSONリクエストは93日に制限され、バリューストリームダッシュボードの使用状況概要は400日に制限されます。
- ビジネスロジックセキュリティスキャン: 各グループは一度に最大20件まで実行でき、GitLabは制限を超える新しいスキャンを拒否します。制限を変更するには、`DUO_WORKFLOW_MAX_CONCURRENT_BL_SECURITY_SCANS_PER_GROUP`環境変数を設定します。制限をオフにするには、`0`に設定します。
- GitLab MCPサーバーの`add_commit`ツール: REST commits APIと同じ制限が適用されます。300MiBを超えるコミットは拒否され、20MiBを超えるコミットはユーザーごとに30秒間に3件までに制限されます。サイズ制限を変更するには、`GITLAB_COMMITS_MAX_REQUEST_SIZE_BYTES` [環境変数](../../administration/instance_limits.md#commits-and-files-api-limits)を設定します。
- 機械学習: 実験実行ページには、各実行の最新1,000件のメトリクス行が表示されます。
- マージリクエスト: `MergeRequest.stack` GraphQLフィールドは、スタックに20を超えるマージリクエストがある場合はマージリクエストを返さず、1回のリクエスト内のすべての`stack`フィールドの合計が420を超える場合はエラーを返します。
- パイプラインスケジュール: UI、REST API、GraphQLで、ユーザーおよびスケジュールごとに1分間に1回、手動でスケジュールを実行できます。REST APIは、`Retry-After`ヘッダーを付けて`429 Too Many Requests`を返します。

レート制限の詳細については、[レート制限](../../rate_limits/_index.md)を参照してください。

### `DropAiEventsCounts`移行がアップグレード中に失敗する {#dropaieventscounts-migration-fails-during-upgrade}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 

  | リリース | 影響を受けるパッチリリース | 修正パッチレベル |
  | ------- | ----------------------- | ----------------- |
  | 19.6    | 19.6.0 - 19.6.1         | 19.6.2            |

GitLab 19.6.0または19.6.1にアップグレードすると、`DropAiEventsCounts`デプロイ後移行が次のようなエラーで失敗することがあります:

```plaintext
PG::DependentObjectsStillExist: ERROR:  cannot drop table ai_events_counts because other objects depend on it
DETAIL:  default value for column id of table gitlab_partitions_dynamic.ai_events_counts_202601 depends on sequence ai_events_counts_id_seq
```

データベースに`ai_events_counts`テーブルのデタッチされたパーティションがまだ存在する場合、移行は失敗します。バックグラウンドジョブは、1週間後にデタッチされた各パーティションをドロップします。その週以内にアップグレードした場合、またはジョブが実行されなかった場合（たとえばインスタンスが停止していたため）、影響を受けます。

この問題を修正するには、GitLab 19.6.2以降にアップグレードしてください。これらのバージョンの移行は、テーブルをドロップする前にデタッチされたパーティションをドロップします。詳細については、[イシュー642088](https://gitlab.com/gitlab-org/gitlab/-/issues/642088)を参照してください。

アップグレードできない場合は、この問題を回避してください:

1. [データベースコンソールを起動します](../../administration/troubleshooting/postgresql.md#start-a-database-console)。
1. デタッチされた`ai_events_counts`パーティションをドロップし、デタッチされたパーティションの一覧から削除します:

   ```sql
   SET lock_timeout = '5s';

   DO $$
   DECLARE
     partition_name text;
   BEGIN
     FOR partition_name IN
       SELECT c.relname
       FROM pg_class c
       JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE n.nspname = 'gitlab_partitions_dynamic'
         AND c.relkind = 'r'
         AND c.relname ~ '^ai_events_counts_[0-9]{6}$'
         AND NOT EXISTS (SELECT 1 FROM pg_inherits i WHERE i.inhrelid = c.oid)
     LOOP
       EXECUTE format('DROP TABLE IF EXISTS gitlab_partitions_dynamic.%I', partition_name);
       DELETE FROM detached_partitions WHERE table_name = partition_name;
       RAISE NOTICE 'Dropped gitlab_partitions_dynamic.%', partition_name;
     END LOOP;
   END $$;

   RESET lock_timeout;
   ```

   これにより、移行が削除するテーブルである`ai_events_counts`のデタッチされたパーティションのみが削除されます。デタッチされた各パーティションには`organizations`テーブルへの外部キーがあるため、このステートメントには`organizations`への短い排他ロックが必要です。`lock_timeout`設定により、ステートメントがそのロックを5秒以上待たないようにするため、他のクエリが長時間ブロックされることはありません。ステートメントが`canceling statement due to lock timeout`で失敗した場合、何も変更されません。インスタンスの負荷が低いときに、もう一度実行してください。複数回実行することもできます。

1. データベース移行を再度実行します:

   - Linuxパッケージ: `sudo gitlab-ctl reconfigure`
   - Docker: コンテナを再起動する
   - セルフコンパイル: `sudo -u git -H bundle exec rake db:migrate RAILS_ENV=production`
   - Helmチャート: `helm upgrade`コマンドをもう一度実行する

### KubernetesエージェントのアドレスがデフォルトでネイティブgRPCに {#agent-for-kubernetes-address-defaults-to-native-grpc}

- 対象: Linuxパッケージ、Helmチャート
- 影響を受けるバージョン: 19.5.0以降

GitLab 19.5では、LinuxパッケージとGitLab Helmチャートは、WebSocketアドレスの代わりに、デフォルトでKubernetesエージェントにネイティブgRPCアドレスを通知します。このアドレスは、エージェントのインストール手順に表示され、`gitlab_kas.external_url`に保存されます。

- Linuxパッケージ: `external_url`がHTTPSを相対URLルートなしで使用し、バンドルされているnginxがHTTP/2でTLSを終端する場合、`wss://gitlab.example.com/-/kubernetes-agent/`の代わりに`grpcs://gitlab.example.com`が使用されます。
- Helmチャート: Gateway APIまたはNGINX Ingressプロバイダーを使用する場合、`wss://kas.example.com`の代わりに`grpcs://kas.example.com`が使用されます。

その他の設定では、WebSocketアドレスが維持されます。GitLab Relay（KAS）は両方のプロトコルを同じポートで提供するため、すでにWebSocket経由で接続されているエージェントは影響を受けません。アップグレード後にインストールされたエージェントはgRPC経由で接続します。これにはエンドツーエンドでHTTP/2が必要です。クラスターとGitLabの間のプロキシがHTTP/2を通過させない場合、新しいエージェントは接続に失敗し、そのエラーはネットワークの問題のように見えます。たとえば、WAFやTLSを検査するプロキシが、HTTP/1.1でGitLabに接続することがあります。その場合は、アドレスを明示的に設定することで、WebSocketの通知を維持してください:

- Linuxパッケージ: `/etc/gitlab/gitlab.rb`内の`gitlab_rails['gitlab_kas_external_url']`。
- Helmチャート: `global.appConfig.gitlab_kas.externalUrl`。

詳細については、[GitLab Relay（KAS）](../../administration/clusters/kas.md)と[KASチャートのドキュメント](https://docs.gitlab.com/charts/charts/gitlab/kas/#agent-connection-protocol)を参照してください。

### Duo Agent Platformのチェックポイント移行 {#duo-agent-platform-checkpoint-migration}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.5.0

GitLab 19.5は、`BackfillDuoWorkflowsCheckpointHeadersAndBlobs`という名前のバッチ化されたバックグラウンド移行をキューに入れます。これは、GitLab Duo Agent Platformのセッションチェックポイントを、テーブル`p_duo_workflows_checkpoints`からテーブル`p_duo_workflows_checkpoint_headers`および`p_duo_workflows_checkpoint_blobs`にコピーします。これは、アプリケーションが現在書き込みおよび読み取りを行っているストレージ形式です。

この移行は、アップグレード後にバックグラウンドで実行されます。新しい形式でまだ保存されていない行のみを処理し、データが保持期間を過ぎているため、30日より古いセッションはスキップします。

アップグレード前に作成されたセッションは、移行の実行中も読み取り可能なままです。後のGitLabバージョンでは古いテーブルを読み取るコードが削除されるため、この移行はそのアップグレードの前に完了する必要があります。19.5を超えてアップグレードする前に、**管理者エリア** > **バックグラウンド移行**ページ（`/admin/background_migrations`）で移行のステータスを確認してください。ステータスの確認方法と移行を手動で完了する方法の詳細については、[バックグラウンド移行](../background_migrations.md)を参照してください。

移行にかかる時間は、インスタンスが過去30日間に保存したセッション数によって異なります。処理された各チェックポイントは、数メガバイトになることがあります。

この移行はデータをコピーし、`p_duo_workflows_checkpoints`から行を削除しないため、移行の実行中はPostgreSQLのディスク使用量が増加します。古いテーブルが使用していた領域は、その日次パーティションが30日間の保持期間を過ぎてドロップされたときにのみ解放されます。セッション数が多いインスタンスでは、ディスク使用量が1時間あたり数ギガバイト増加することがあります。

GitLab 19.5にアップグレードする前に:

1. 古いテーブルのサイズを確認します。PostgreSQLコンソールで、たとえばLinuxパッケージインストールの`sudo gitlab-psql`で、次を実行します:

   ```sql
   SELECT pg_size_pretty(sum(pg_total_relation_size(relid)))
   FROM pg_partition_tree('p_duo_workflows_checkpoints')
   WHERE isleaf;
   ```

1. PostgreSQLデータボリュームに、この量以上の空き容量があり、さらに移行が生成する先行書き込みログ（WAL）のための余裕があることを確認してください。データベースレプリカまたはWALアーカイブを使用している場合は、それらのボリュームの空き容量も確認してください。

移行の実行中にディスク容量が不足した場合は、[移行を一時停止し](../background_migrations.md#pause-a-migration)、ディスク容量を追加してから、移行を再開してください。[バッチ化されたバックグラウンド移行API](../../api/admin/batched_background_migrations.md)を使用して、移行を一時停止および再開することもできます。`active`ステータスの移行のみを一時停止できます。

### アップロードタイプ別のGeoアップロードチェックサム処理がデフォルトで有効化 {#geo-upload-checksumming-by-upload-type-enabled-by-default}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Geo
- 影響を受けるバージョン: 19.5.0

GitLab 19.5では、Geoはアップロードの種類ごとに23個の新しいデータタイプ（たとえばプロジェクトアップロードやグループアップロードなど）を追加します。新しいデータタイプを使用するのはプライマリサイトのみで、バックグラウンドで各データタイプのアップロードのチェックサム処理を行います。セカンダリサイトは、既存のアップロードデータタイプを通じてアップロードのレプリケーションと検証を引き続き行います。

プライマリでは、ほとんどのアップロードが既存のアップロードデータタイプのチェックサムを再利用するため、GitLabはまだ成功したチェックサムがないファイルのみを読み取ります。チェックサム処理は、プライマリサイトの**検証の並行処理の制限**を他のすべてのデータタイプと共有します。数百万件のアップロードがあるサイトでは、多くのサイトが以前のバージョンからアップグレードして使用している制限値`1`のもとで、チェックサム処理に数日かかることがあります。チェックサム処理の実行中に制限を引き上げ、データベース負荷を監視し、その後元の値に戻すことができます。GitLabのテストでは、制限を`1`から`10`に引き上げることで、アップロードのチェックサム処理が約8倍高速化し、追加のデータベース負荷はわずかでした。詳細については、[Geoのチューニング](../../administration/geo/replication/tuning.md#changing-the-syncverification-concurrency-values)を参照してください。

1つのデータタイプのチェックサム処理を停止するには、[その両方の機能フラグを無効にする](../../administration/feature_flags/_index.md#how-to-enable-and-disable-features-behind-flags)必要があります: `geo_<name>_upload_replication`および`geo_<name>_upload_force_primary_checksumming`。ここで`<name>`は、たとえば`project`や`group`です。`_replication`フラグのみを無効にしても、チェックサム処理は停止しません。

### GeoのSSHプロキシがデフォルトで有効化 {#geo-ssh-proxying-enabled-by-default}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Helmチャート
- 影響を受けるバージョン: 19.4.0

GitLab 19.4以降、次の機能フラグがデフォルトで有効になっています:

- `geo_proxy_fetch_ssh_to_primary`
- `geo_proxy_push_ssh_to_primary`

この変更により、バンドルされているNGINX Ingressを使用するCloud Native GitLabデプロイでは、以下のいずれかを行う必要があります:

- このロールアウトの前に[Envoy GatewayによるGateway API](#nginx-ingress-replaced-by-gateway-api-with-envoy-gateway)を使用するようにアップグレードする。または、
- ロールアウト後に両方の機能フラグを無効にする。

そうしないと、Geoセカンダリ経由のSSHフェッチとプッシュがハングしたり、タイムアウトしたりすることがあります。

詳細については、SSHプロキシに関する[Geoトラブルシューティングドキュメント](../../administration/geo/replication/troubleshooting/ssh_proxying.md)を参照してください。

### `SKIP_REPOSITORIES_PATHS`を使用した復元で既存のリポジトリが保持される {#restores-that-use-skip_repositories_paths-keep-existing-repositories}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.4.0

GitLab 19.4以降では、`SKIP_REPOSITORIES_PATHS`がその復元からリポジトリを除外する場合、復元はインスタンス上にすでに存在するリポジトリを保持します。これは、復元のためにそのオプションを指定した場合と、バックアップがそのオプション付きで作成されていた場合の両方に適用されます。これには、以前のバージョンで作成されたバックアップも含まれます。これは、復元がバックアップマニフェスト（`backup_information.yml`）からも除外パスを読み取るためです。

以前は、どちらの場合も、`REPOSITORIES_PATHS`も指定されていない限り、復元はまず復元先のストレージ内のすべてのリポジトリを削除していました。除外されたリポジトリもそれらと一緒に削除され、復元自体からも除外されていたため、そのバックアップではそれらを復元することができませんでした。

`REPOSITORIES_PATHS`も`SKIP_REPOSITORIES_PATHS`も適用されない完全復元では、引き続きバックアップに含まれていないリポジトリが削除されます。

復元プロセスがリポジトリをクリアするために以前の動作に依存している場合は、代わりに完全復元を実行するか、復元の前にそれらのリポジトリを削除してください。

詳細については、[特定のリポジトリを復元する](../../administration/backup_restore/restore_gitlab.md#restore-specific-repositories)と[イシュー610910](https://gitlab.com/gitlab-org/gitlab/-/issues/610910)を参照してください。

### 信頼されていないグループSAML IDが信頼済みに復元される {#untrusted-group-saml-identities-are-restored-to-trusted}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.4.0

GitLab 18.10、18.11、19.0、19.1、19.2、19.3では、[SAML IDs API](../../api/saml.md)を使用してグループSAML IDの`extern_uid`を更新すると、そのIDが信頼されていないとマークされ、影響を受けたユーザーはIDを再度リンクするまでSAMLシングルサインオンでサインインできませんでした。

GitLab 19.4では、この動作が元に戻されます。グループオーナーはグループのIDプロバイダーを制御するため、グループオーナーはすでにIDプロバイダーを通じて任意の`NameID`をアサートできます。デプロイ後移行は、すべてのグループSAML IDに対して`trusted_extern_uid`を`true`に戻すため、影響を受けたユーザーは再びSAMLシングルサインオンでサインインできます。

詳細については、[イシュー608236](https://gitlab.com/gitlab-org/gitlab/-/issues/608236)を参照してください。

### 監査イベントストリーミングジョブがCI/CDジョブトークンリクエストのためにRedisを満杯にする {#audit-event-streaming-jobs-fill-redis-for-cicd-job-token-requests}

{{< details >}}

- プラン: Ultimate

{{< /details >}}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 

  | リリース | 影響を受けるパッチリリース | 修正パッチレベル |
  | ------- | ----------------------- | ----------------- |
  | 19.3    | 19.3.0 - 19.3.7         | 19.3.8            |
  | 19.4    | 19.4.0 - 19.4.3         | 19.4.5            |

GitLab 19.3は、デフォルトで新しいレート制限機能をオンにします。[CI/CDジョブトークン](../../ci/jobs/ci_job_token.md)で認証する各リクエストについて、レート制限機能はエンドポイントよりも前にユーザーを識別します。各識別は`user_authenticated_using_job_token`監査イベントを作成するため、GitLabはリクエストごとにこのイベントを複数回ストリーミングします。管理者が認証済みまたは未認証の[APIレート制限](../../administration/settings/user_and_ip_rate_limits.md)をオンにしていた場合、`Rack::Attack`レート制限機能も19.3より前のバージョンでこれらのイベントを作成します。

インスタンスまたはトップレベルグループのアクティブな[ストリーミング先](../../administration/compliance/audit_event_streaming.md)が`user_authenticated_using_job_token`イベントタイプをストリーミングしている場合、インスタンスは影響を受けます。イベントタイプフィルターのないストリーミング先は、すべてのイベントタイプをストリーミングします。影響を受けたインスタンスでは、Runnerがジョブトークンを使用してジョブログを送信するため、実行中のすべてのCI/CDジョブによって多数の`AuditEvents::AuditEventStreamingWorker`ジョブがSidekiqに追加されます。Sidekiqが処理する速度よりも速くジョブがキューに入れられると、Redisメモリが満杯になるまで増加し、GitLabは動作を停止します。

この問題を修正するには、GitLab 19.3.8以降、またはGitLab 19.4.5以降にアップグレードしてください。

アップグレードできない場合は、アクティブなすべてのストリーミング先で次のいずれかを行ってください:

- `user_authenticated_using_job_token`を除く、必要なイベントタイプを列挙したイベントタイプフィルターを設定します。詳細については、[インスタンスのイベントフィルターを更新する](../../administration/compliance/audit_event_streaming.md#update-event-filters)または[トップレベルグループの場合](../../user/compliance/audit_event_streaming.md#update-event-filters)を参照してください。
- [インスタンス](../../administration/compliance/audit_event_streaming.md#deactivate-a-streaming-destination)または[トップレベルグループ](../../user/compliance/audit_event_streaming.md#deactivate-a-streaming-destination)のストリーミング先を無効化します。

イベントタイプフィルターは許可リストです。`user_authenticated_using_job_token`のみを含むフィルターは、そのイベントタイプのみをストリーミングし、この問題を修正しません。GitLabは拒否リストを確認する前にストリーミングジョブをキューに入れるため、グループ先での拒否リストエントリもこの問題を修正しません。

詳細については、[イシュー631338](https://gitlab.com/gitlab-org/gitlab/-/work_items/631338)を参照してください。

### GitLab Duo Self-Hosted AIゲートウェイURLがアップグレード後にクリアされる {#gitlab-duo-self-hosted-ai-gateway-urls-cleared-after-upgrade}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.2.0
- 修正バージョン: 19.2.1

インスタンスをGitLab 19.2.0に直接アップグレードすると、GitLab Duo Self-Hostedサービスエンドポイントの設定がクリアされる可能性があります。**管理者エリア** > **GitLab Duo** > **設定** > **サービスエンドポイント**の以下のフィールドがアップグレード後に空になる可能性があります:

- **ローカルAIゲートウェイURL**
- **GitLab Duo Agent PlatformサービスのローカルURL**

その他の関連する設定もデフォルトに戻る可能性があります。GitLab Duo Self-Hostedの機能は、URLが手動で再入力されるまで動作を停止します。

この問題は、GitLab 19.2.1以降にアップグレードする場合には発生しません。

19.2.0にすでにアップグレードしていて影響を受けている場合は、**管理者エリア** > **GitLab Duo** > **設定** > **サービスエンドポイント**で正しいAIゲートウェイエンドポイントURLを復元し、変更を保存してください。詳細については、[イシュー606458](https://gitlab.com/gitlab-org/gitlab/-/work_items/606458)を参照してください。

### 新しいグループでマージリクエストAPI呼び出しにSHAパラメータが必要 {#new-groups-require-sha-parameter-for-merge-requests-api-calls}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 

  | リリース | 影響を受けるパッチリリース | 修正パッチレベル |
  | ------- | ----------------------- | ----------------- |
  | 19.2    | 19.2.0 - 19.2.5         | 19.2.6            |
  | 19.3    | 19.3.0 - 19.3.1         | 19.3.2            |

GitLab 19.2は、グループおよびインスタンスレベルで`require_sha_for_merge`設定を導入します。有効にすると、[マージリクエストをマージする](../../api/merge_requests.md#merge-a-merge-request)APIエンドポイントは、有効なコミット`sha`パラメータを含まない呼び出しを拒否します。

GitLab 19.2および19.3にアップグレードした後に作成されたグループは、インスタンスまたは祖先グループが`lock_require_sha_for_merge`を使用して設定をロックしていない限り、デフォルトで`require_sha_for_merge`が有効になります。設定がロックされている場合、新しいグループは代わりにロックされた値を継承します。既存のグループは影響を受けません。

19.2または19.3に更新した後、自動化ツールまたはAPIクライアントが`sha`パラメータなしでマージエンドポイントを呼び出す場合、要件を無効にして設定をロックしない限り、それらのクライアントはすべての新しいグループで失敗します。

すべての新しいグループに対してこの要件を無効にするには、[アプリケーション設定API](../../api/settings.md#available-settings)を通じて、`require_sha_for_merge`を`false`に設定し、`lock_require_sha_for_merge`を有効にします。

この設定は、GitLab 19.2.6およびGitLab 19.3.2でデフォルトで無効に変更されました。

### コンテナレジストリメタデータデータベースがデフォルトでプリファーモードで有効化される {#container-registry-metadata-database-enabled-by-default-in-prefer-mode}

- 対象: Linuxパッケージ、自己コンパイル
- 影響を受けるバージョン: 19.0.0、19.0.1

GitLab 19.0では、既存のインストールで`registry['database']['enabled']`が`/etc/gitlab/gitlab.rb`で明示的に設定されていない場合、コンテナレジストリメタデータデータベースは`prefer`モードをデフォルトとします。preferモードでは、レジストリはメタデータデータベースの使用を試行します。既存のレジストリデータがデータベースにインポートされていない場合、レジストリは起動時に従来のファイルシステムメタデータにフォールバックします。

バグ（[イシュー600955](https://gitlab.com/gitlab-org/gitlab/-/work_items/600955)）のため、レジストリルーターはプリファーフォールバック検出が実行される前に初期化されました。これにより、すべての`/gitlab/v1/`ルートでnilポインター逆参照パニックが発生し、レジストリUIがグループレベルのストレージサイズをポーリングする際に`HTTP 500`エラーが発生しました。実際のDockerプッシュおよびプルプロトコル（`/v2/`）は、このバグの影響を受けません。

このバグはGitLab 19.0.2で修正されており、コンテナレジストリ`v4.40.1-gitlab`が含まれています。

19.0.0または19.0.1を実行していて、`/var/log/gitlab/registry/current`の`handlers.(*repositoryHandler).HandleGetRepository`で繰り返し`runtime error: invalid memory address or nil pointer dereference`のパニックが発生する場合は、以下の回避策を適用してください:

1. 次の内容を`/etc/gitlab/gitlab.rb`に追加します。

   ```ruby
   registry['database'] = {
     'enabled' => false
   }
   ```

1. レジストリを再構成して再起動します:

   ```shell
   sudo gitlab-ctl reconfigure
   sudo gitlab-ctl restart registry
   ```

19.0.2以降にアップグレードした後、オーバーライドを削除し、再度再構成してデフォルトの動作を復元します。

詳細については、[コンテナレジストリのメタデータデータベースドキュメント](../../administration/packages/container_registry_metadata_database.md)を参照してください。

### コンテナレジストリS3ストレージドライバーがs3_v2に置き換えられる {#container-registry-s3-storage-driver-replaced-by-s3_v2}

- 対象: Linuxパッケージ、自己コンパイル
- 影響を受けるバージョン: 

  | 変更内容                                                                  | リリース        | 影響を受けるパッチリリース | 修正パッチレベル        |
  | ----------------------------------------------------------------------- | -------------- | ----------------------- | ------------------------ |
  | `s3`ドライバーが`s3_v2`に置き換え                                         | 19.0以降 | すべてのパッチリリース      | 該当なし（意図的な変更） |
  | `checksum_disabled`が`DeleteObjects`チェックサムヘッダーを削除しない | 19.0 - 19.1    | すべてのパッチリリース      | 19.2.0                   |

GitLab 19.0では、レガシーの`s3`コンテナレジストリストレージドライバー（AWS SDK v1）が削除されます。`s3`および`s3aws`ドライバー名は、現在`s3_v2`ドライバー（AWS SDK v2）のエイリアスになっています。以前のドライバー名は引き続き機能するため、再設定されたことのないインスタンスも、アップグレード時にAWS SDK v2に移行します。

この変更は、2つのグループのインストールに影響します:

- Ceph RGW、MinIO、OVH S3などのS3互換オブジェクトストレージバックエンドを使用しているインストール。
- AWS S3を使用し、アウトバウンドネットワークトラフィックを制限しているインストール。詳細については、[AWS S3での署名付きURLホスト名](#presigned-url-hostnames-on-aws-s3)を参照してください。

`s3_v2`ドライバーは、非AWS S3互換バックエンドに2つの破壊的変更をもたらします:

- `regionendpoint`には、スキームを含む完全なURIが必要です。`s3_v2`ドライバーは、`regionendpoint`の値に`https://`（または`http://`）を必要とします。`storage.example.com`のようなベアホスト名は無効になり、起動エラーが発生します:

  ```plaintext
  endpoint rule error, Custom endpoint `storage.example.com` was not a valid URI
  ```

  設定を更新して、スキームを含めます:

  ```ruby
  registry['storage'] = {
    's3_v2' => {
      'regionendpoint' => 'https://storage.example.com',
      # ...
    }
  }
  ```

- AWS SDK v2は、強化されたチェックサムをデフォルトで送信します。`s3_v2`ドライバーは、アップロード時に`x-amz-content-sha256`とCRC64NVMEチェックサムを送信します。Ceph RGW、以前のMinIOバージョン、OVH S3、およびその他のS3互換バックエンドは、これらをHTTP 400（`XAmzContentSHA256Mismatch`）で拒否する場合があります。この動作を無効にするには、`'checksum_disabled' => true`を追加してください。

  GitLab 19.0および19.1では、`checksum_disabled`は`DeleteObjects`呼び出しからチェックサムヘッダーを削除しません。これらのバージョンでは、`checksum_disabled`が`true`であっても、レジストリは`DeleteObjects`呼び出しでCRC32チェックサムヘッダーを送信します。これを変更する`gitlab.rb`設定はありません。バックエンドがこのヘッダーを拒否する場合、blob削除をトリガーするイメージプッシュは、`MissingContentMD5`または`InvalidRequest`エラーで失敗します。

  GitLab 19.2.0は、コンテナレジストリ`v4.40.2-gitlab`でこの問題を修正します。`checksum_disabled`が`true`のとき、レジストリは`DeleteObjects`呼び出しでチェックサムヘッダーの代わりに`Content-MD5`ヘッダーを送信します。

  この問題を解決するには、`checksum_disabled`を`true`に設定し、GitLab 19.2.0以降にアップグレードしてください。セルフコンパイルインストールでは、レジストリも`v4.40.2-gitlab`以降にアップグレードしてください。アップグレードできない場合は、S3互換ストレージバックエンドをCRC32チェックサムヘッダーをサポートするバージョンにアップグレードしてください。最小バージョンについては、ストレージプロバイダーのドキュメントを参照してください。詳細については、[イシュー2309](https://gitlab.com/gitlab-org/container-registry/-/issues/2309)を参照してください。

Ceph RGWおよびほとんどのS3互換バックエンドでは、次のように設定を更新してください:

```ruby
registry['storage'] = {
  's3_v2' => {
    'accesskey' => '<your-access-key>',
    'secretkey' => '<your-secret-key>',
    'bucket' => '<your-bucket>',
    'region' => '<your-region>',
    'regionendpoint' => 'https://<your-s3-endpoint>',
    'pathstyle' => true,
    'checksum_disabled' => true
  }
}
```

詳細については、[コンテナレジストリオブジェクトストレージのドキュメント](../../administration/packages/container_registry.md#use-object-storage)と[非推奨通知](../deprecations.md#s3-storage-driver-aws-sdk-v1-for-the-container-registry)を参照してください。

#### AWS S3での署名付きURLホスト名 {#presigned-url-hostnames-on-aws-s3}

レジストリがblobを提供するとき、クライアントを署名付きS3 URLにリダイレクトします。AWS SDK v2は、レジストリ設定内のリージョンに対するS3エンドポイントを解決するため、これらの署名付きURLは、AWS SDK v1が返していたグローバルな`s3.amazonaws.com`ホスト名の代わりに、`s3.us-east-1.amazonaws.com`のようなリージョンホスト名を使用することがあります。

レジストリ自体は引き続き機能しますが、クライアントは新しいホスト名に到達できる必要があります。プロキシ、ファイアウォール、またはセキュアWebゲートウェイでアウトバウンドトラフィックをフィルタリングしている環境では、`s3.amazonaws.com`のみを含む許可リストがリダイレクト先をブロックします。その後、イメージのプルは、S3ではなくフィルタリングデバイスが返す`403 Forbidden`応答で失敗します。

アップグレード前に、コンテナイメージクライアントからのアウトバウンドトラフィックをフィルタリングするデバイスの許可リストに、バケットリージョンのリージョンホスト名を追加してください。Amazon S3全体をカバーするワイルドカードではなく、`s3.eu-west-2.amazonaws.com`のような、お使いのリージョンに固有のリージョンホスト名を使用してください。

インスタンスがS3 VPCエンドポイントまたは他の固定エンドポイントを使用している場合は、`regionendpoint`をそのエンドポイントに設定して、署名付きURLが自分が制御するホスト名を使用するようにしてください。詳細については、[オブジェクトストレージを使用する](../../administration/packages/container_registry.md#use-object-storage)を参照してください。

アップグレード後にblobプルを検証するには:

1. 数メガバイトより大きいイメージをプルして、プルがキャッシュからではなくblobリダイレクトによって提供されるようにします:

   ```shell
   docker pull gitlab.example.com:5050/mygroup/myproject/myimage:latest
   ```

1. プルが失敗した場合は、blobを直接リクエストしてリダイレクト先を確認します:

   ```shell
   curl --head "https://gitlab.example.com:5050/v2/mygroup/myproject/myimage/blobs/<digest>"
   ```

   `location`応答ヘッダーで、クライアントがリダイレクトされるホスト名を確認し、そのホスト名が送信制御で許可されていることを確認してください。

### Geoデザイン管理レプリケーションでプロジェクトが`nil`の場合に`NoMethodError`が発生する {#geo-design-management-replication-nomethoderror-when-project-is-nil}

- 対象: Geo
- 影響を受けるバージョン: 16.0.0 - 19.0.1

Geoセカンダリサイトでは、関連するプロジェクトが削除され、孤立した`DesignManagement::Repository`レコードが残された場合に、デザイン管理リポジトリのレプリケーション中に`NoMethodError`が発生する可能性があります。GitLab 19.0.2でこの問題が修正されます。

詳細については、[イシュー597049](https://gitlab.com/gitlab-org/gitlab/-/issues/597049)を参照してください。

### PostgreSQL 17の最小要件 {#postgresql-17-minimum-requirement}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.0.0

PostgreSQLの最小サポートバージョンはバージョン17になりました。GitLab 19.0をインストールする前に:

- バンドルされたPostgreSQL 16を使用している場合は、[バンドルされたPostgreSQLサーバーをアップグレード](https://docs.gitlab.com/omnibus/settings/database.html#upgrade-packaged-postgresql-server)してください。
- [外部PostgreSQL](../../administration/postgresql/external.md)インスタンスを使用している場合は、PostgreSQL 17にアップグレードしてください。

詳細については、[非推奨通知](../deprecations.md#support-for-postgresql-16)を参照してください。

### WebhookペイロードのタイムスタンプがISO 8601形式に変更 {#webhook-payload-timestamps-changed-to-iso-8601-format}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.0.0

GitLab 19.0より前は、Webhookペイロード内のタイムスタンプ値（たとえば`object_attributes.created_at`）は、タイムゾーンに続けて`YYYY-MM-DD HH:MM:SS`形式を使用していました。例: `2026-04-23 12:30:45 UTC`。GitLab 19.0以降、これらのタイムスタンプは、ミリ秒精度とタイムゾーン指定子を含むISO 8601形式を使用します。例: `2026-04-23T12:30:45.123Z`。

この変更は、1つの例外を除き、プロジェクトWebhook、グループWebhook、カスタムWebhookテンプレートのすべてのタイムスタンプに適用されます。パイプラインイベントは、`builds[]`および`bridges[]`内の`created_at`、`started_at`、`finished_at`フィールドについては、以前の形式を維持します。

Webhookレシーバーがこれらのタイムスタンプフィールドを解析する場合は、ミリ秒精度のISO 8601を受け入れるように更新してください。各フィールドの形式については、[Webhookイベント](../../user/project/integrations/webhook_events.md)を参照してください。

この変更は、[マージリクエスト233400](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/233400)で導入されました。これは[イシュー622832](https://gitlab.com/gitlab-org/gitlab/-/work_items/622832)で追跡されています。

### Geoコンテナリポジトリ同期がOCIイメージインデックスタグをサイレントにスキップする {#geo-container-repository-sync-silently-skips-oci-image-index-tags}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Geo（コンテナレジストリ）
- 影響を受けるバージョン: 

  | リリース | 影響を受けるパッチリリース | 修正パッチレベル |
  | ------- | ----------------------- | ----------------- |
  | 19.0    | 19.0.0 - 19.0.1         | 19.0.2            |

Geoセカンダリサイトでは、コンテナリポジトリ同期が、マニフェストがOCIイメージインデックス（`application/vnd.oci.image.index.v1+json`）であるタグをサイレントにスキップしました。マルチアーキテクチャイメージとBuildKitキャッシュのタグは、一般的にこのマニフェストタイプを使用します。エラーは発生せず、タグのカウントは一致しましたが、セカンダリからの影響を受けたタグの`docker pull`は`manifest unknown`を返しました。同じ根本原因により、同期で削除できない孤立したタグがセカンダリに残されました。

プライマリサイトとセカンダリサイトの両方を修正済みバージョンにアップグレードすると、新しく同期されたタグは正しくなります。以前影響を受けたリポジトリは、次回の検証サイクルで収束します。これには再検証間隔（既定では90日）までかかる場合があります。影響を受けたリポジトリを直ちに修正するには、[セカンダリサイトでコンテナリポジトリを再同期](../../administration/geo/replication/container_registry.md#manually-trigger-a-container-registry-sync-event)してください。

詳細については、[イシュー600486](https://gitlab.com/gitlab-org/gitlab/-/work_items/600486)を参照してください。

### Geo検証の並行処理の制限がグローバル合計として適用 {#geo-verification-concurrency-limit-applied-as-a-global-total}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

- 対象: Geo
- 影響を受けるバージョン: 19.3.0

Geoサイト設定の**検証の並行処理の制限**は、すべてのデータタイプを合わせて、サイト上で同時に実行される検証ジョブ数に対する単一のグローバル制限として適用されるようになりました。以前は、設定された値は適用前にデータタイプ数で割られていたため、実効並行処理数は低くなり、データタイプが追加または統合されるたびに変化していました。

使用中の実効並行処理数を維持し、検証負荷の急増を避けるために、GitLab 19.3は各サイトの保存された**検証の並行処理の制限**を自動的に`max(1, floor(previous_value / number_of_data_types))`に再スケーリングします。その結果、管理者UIに表示され、APIが返す値は減少します。アップグレード後に設定を確認して再調整してください。APIまたはInfrastructure as Codeを通じてこの設定を管理している場合は、保存されている値を一致するように更新してください。

詳細については、[イシュー596579](https://gitlab.com/gitlab-org/gitlab/-/work_items/596579)を参照してください。

### ドライランモードが`auth.log`へのログ記録を停止 {#dry-run-mode-no-longer-logs-to-authlog}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.3.0以降

GitLab 19.3以降、LabKitレート制限機能は、`Rack::Attack`レート制限機能の代わりに[ユーザーおよびIPレート制限](../../administration/settings/user_and_ip_rate_limits.md)を適用します。[ドライランモード](../../administration/settings/user_and_ip_rate_limits.md#try-out-throttling-settings-before-enforcing-them)では、リクエストが制限に達したときに、GitLabは`env`を`track`に設定したメッセージを`auth.log`または`auth_json.log`にもはや書き込みません。

- GitLab 19.3および19.4では、PrometheusメトリクスのみがユーザーまたはIPアドレスなしでこれらのリクエストをカウントします: GitLab 19.3では`action="log"`を伴う`gitlab_labkit_rate_limiter_calls_total`、GitLab 19.4では`result="log"`を伴う`gitlab_labkit_rate_limiter_rule_evaluations_total`です。
- GitLab 19.5以降では、リクエストごとの構造化ログ内の`rate_limit_state`フィールドを確認してください。

詳細については、[イシュー635754](https://gitlab.com/gitlab-org/gitlab/-/work_items/635754)を参照してください。

### 許可リストに登録されたユーザーからのリクエストに`throttle_user_allowlist`のマークが付かない {#requests-from-allowlisted-users-not-marked-with-throttle_user_allowlist}

- 対象: すべてのインストール方法
- 影響を受けるバージョン: 19.3.0以降

GitLab 19.3以降、[ユーザー許可リスト](../../administration/settings/user_and_ip_rate_limits.md#allow-specific-users-to-bypass-authenticated-request-rate-limiting)内のユーザーからのリクエストは、引き続きレート制限機能をバイパスします。ただし、`production_json.log`および`api_json.log`は、他のほとんどのリクエストが持つ値である`"throttle_safelist":"throttle_user_allowlist"`の代わりに、これらのリクエストに`"throttle_safelist":"labkit_fully_enforced"`のマークを付けます。

GitLab 19.5以降では、`rate_limit_state`フィールドは、`user_allowlist`ルールに対してこれらのリクエストを`skip`結果として記録します（例: `rack_request:user_allowlist:skip`）。

詳細については、[イシュー635759](https://gitlab.com/gitlab-org/gitlab/-/work_items/635759)を参照してください。

### Ubuntu 20.04のLinuxパッケージサポートが終了しました {#linux-package-support-for-ubuntu-2004-discontinued}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.0.0

Ubuntu 20.04は2025年5月に標準サポートが終了しました。GitLab 19.0以降、Ubuntu 20.04用のLinuxパッケージは提供されなくなりました。GitLab 18.11がこのディストリビューション向けパッケージの最後のリリースです。GitLab 19.0にアップグレードする前に、Ubuntu 22.04または別の[サポートされているオペレーティングシステム](../../install/package/_index.md#supported-platforms)に移行してください。

詳細については、[非推奨通知](../deprecations.md#linux-package-support-for-ubuntu-2004)を参照してください。

### Redis 6のサポートが削除されました {#redis-6-support-removed}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.0.0

GitLab 19.0でRedis 6のサポートが削除されました。外部のRedis 6デプロイを使用している場合は、アップグレードする前にRedis 7.0以上またはValkey 7.2に移行してください。Redis 7.2またはValkey 7.2が推奨されます。Redis 7.0はアップストリームでEOL（End-of-Life）に達しましたが、Amazon ElastiCache for Redis 7.1のように、一部のケースではベンダーによって積極的にメンテナンスされています。Linuxパッケージに含まれるバンドルされたRedisは、GitLab 16.2以降Redis 7を使用しており、影響を受けません。

詳細については、[非推奨通知](../deprecations.md#support-for-redis-6)を参照してください。

### MattermostがLinuxパッケージから削除されました {#mattermost-removed-from-the-linux-package}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.0.0

バンドル版Mattermostは、GitLab 19.0でLinuxパッケージから削除されました。現在、バンドルされたMattermostを使用している場合は、移行手順について[LinuxパッケージからMattermost Standaloneへの移行](https://docs.mattermost.com/administration-guide/onboard/migrate-gitlab-omnibus.html)を参照してください。バンドルされたMattermostを使用していない場合は、影響を受けません。

GitLab 19.0にアップグレードする前に、`/etc/gitlab/gitlab.rb`からすべての`mattermost[...]`設定を削除またはコメントアウトしてください。いずれかの`mattermost[...]`キーが残っている場合、パッケージのインストール直後に`gitlab-ctl reconfigure`が以下のメッセージで中断します:

```plaintext
RuntimeError: Removed configurations found in gitlab.rb. Aborting reconfigure.
```

> [!warning]
> 特定の18.11.xバージョンからアップグレードする場合の動作は異なります:
>
> - 18.11.0から18.11.6: アップグレードは古いMattermost設定を検知しないため、クリーンアップが不完全でも警告なしでアップグレードが続行されます。アップグレード前にMattermostキーの削除を検証するために`gitlab-ctl check-config --version 19.0.x`に依存しないでください（[イシュー9916](https://gitlab.com/gitlab-org/omnibus-gitlab/-/work_items/9916)）。
> - 18.11.7: すべての`mattermost[...]`キーが`gitlab.rb`から削除されていても、アップグレードはブロックされます。このブロックは、GitLabがノードキャッシュ内で無条件に生成した古いMattermostシークレットによって引き起こされる誤検出です。アップグレードのブロックを解除するには、次のいずれかのオプションを使用してください:
>   - 19.0にアップグレードする前に、18.11.9以降にアップグレードしてください。
>   - [手動の回避策](https://gitlab.com/gitlab-org/omnibus-gitlab/-/work_items/10001#workaround)を適用してください。

詳細については、[非推奨通知](../deprecations.md#mattermost-bundled-with-linux-package)を参照してください。

### SUSEディストリビューション向けのLinuxパッケージサポートが終了しました {#linux-package-support-for-suse-distributions-discontinued}

- 対象: Linuxパッケージ
- 影響を受けるバージョン: 19.0.0

SUSEディストリビューション向けのLinuxパッケージサポートはGitLab 19.0で終了します。これにはopenSUSE Leap 15.6、SUSE Linux Enterprise Server 12.5、およびSUSE Linux Enterprise Server 15.6が含まれます。GitLab 18.11がこれらのディストリビューション向けのLinuxパッケージを搭載した最後のバージョンです。SUSEディストリビューションの使用を継続するには、[GitLabのDockerデプロイ](../../install/docker/installation.md)に移行してください。

詳細については、[非推奨通知](../deprecations.md#linux-package-support-for-suse-distributions)を参照してください。

### SpamcheckがLinuxパッケージとGitLab Helmチャートから削除されました {#spamcheck-removed-from-linux-package-and-gitlab-helm-chart}

- 対象: Linuxパッケージ、Helmチャート
- 影響を受けるバージョン: 19.0.0

[Spamcheck](../../administration/reporting/spamcheck.md)はGitLab 19.0でLinuxパッケージとGitLab Helmチャートから削除されました。現在Spamcheckを使用していないお客様は影響を受けません。バンドル版のSpamcheckを使用している場合、[Docker](https://gitlab.com/gitlab-org/gl-security/security-engineering/security-automation/spam/spamcheck)を使用して個別にデプロイできます。データ移行は不要です。

詳細については、[非推奨通知](../deprecations.md#spamcheck-support-in-the-linux-package-and-gitlab-helm-chart)を参照してください。

### NGINX IngressがEnvoy Gatewayを伴うゲートウェイAPIに置き換えられました {#nginx-ingress-replaced-by-gateway-api-with-envoy-gateway}

- 対象: Helmチャート
- 影響を受けるバージョン: 19.0.0

Envoy Gatewayを伴うゲートウェイAPIが、GitLab 19.0のGitLab Helmチャートにおけるデフォルトのネットワーク設定となり、2026年3月にサポート終了となったNGINX Ingressを置き換えます。Envoy Gatewayへの移行がすぐに実行できない場合は、バンドルされているNGINX Ingressを明示的に再有効化できます。これはGitLab 20.0での削除が提案されるまで利用可能です。この変更は、Linuxパッケージで使用されているNGINX、または外部管理のIngressもしくはゲートウェイAPIコントローラーを使用しているHelmチャートインスタンスには影響しません。

詳細な移行手順については、[Helmチャート10.0アップグレードノート](https://docs.gitlab.com/charts/releases/10_0/)を参照してください。

詳細については、[非推奨通知](../deprecations.md#support-for-nginx-ingress)を参照してください。

### バンドル版PostgreSQL、Redis、MinIOがGitLab Helmチャートから削除されました {#bundled-postgresql-redis-and-minio-removed-from-gitlab-helm-chart}

- 対象: Helmチャート
- 影響を受けるバージョン: 19.0.0

バンドル版Bitnami PostgreSQL、Bitnami Redis、およびMinIOチャートは、GitLab 19.0でGitLab HelmチャートおよびGitLab Operatorから削除され、代替品はありません。これらのコンポーネントは概念実証およびテスト環境のみを目的としており、本番環境での使用は推奨されません。これらのバンドルサービスを伴うインスタンスを実行している場合は、GitLab 19.0にアップグレードする前に、[移行ガイド](https://docs.gitlab.com/charts/installation/migration/bundled_chart_migration/)に従って外部サービスを設定してください。

詳細については、[非推奨通知](../deprecations.md#support-for-bundled-postgresql-redis-and-minio-in-gitlab-helm-chart)を参照してください。

### LinuxパッケージRPMインストールにおける孤立した`.agents`および`.claude`ディレクトリ {#orphaned-agents-and-claude-directories-on-linux-package-rpm-installs}

- 対象: Linuxパッケージ（RPM）
- 影響を受けるバージョン: 

  | リリース | 影響を受けるパッチリリース | 修正パッチレベル |
  |:--------|:------------------------|:------------------|
  | 19.0    | 19.0.0 - 19.0.2         | 19.0.3            |
  | 19.1    | 19.1.0                  | 19.1.1            |

影響を受けたパッチリリースのLinuxパッケージには、誤って`/opt/gitlab/embedded/service/gitlab-rails/`の下に2つのディレクトリが含まれていました:

- `.agents/`
- `.claude/`

これらのディレクトリは、修正済みパッチレベルからパッケージペイロードから除外され、GitLab 19.2以降ではデフォルトで除外されます。詳細については、[イシュー603547](https://gitlab.com/gitlab-org/gitlab/-/issues/603547)を参照してください。

RPMベースのディストリビューションでは、RPMは、ディレクトリにファイルが含まれている場合、所有しなくなったディレクトリを削除しません。LinuxパッケージRPMインストールを修正済みバージョンを過ぎてアップグレードした後でも、これらのディレクトリはディスク上に残る可能性があります:

- `/opt/gitlab/embedded/service/gitlab-rails/.agents`
- `/opt/gitlab/embedded/service/gitlab-rails/.claude`

RPMはこれらの孤立したディレクトリを自動的に削除しません。これらのディレクトリを確認し、存在する場合は手動で削除してください:

1. ディレクトリが存在するかどうかを確認します:

   ```shell
   ls -la /opt/gitlab/embedded/service/gitlab-rails/.agents \
          /opt/gitlab/embedded/service/gitlab-rails/.claude
   ```

1. ディレクトリが存在する場合は、削除します:

   ```shell
   sudo rm -rf /opt/gitlab/embedded/service/gitlab-rails/.agents \
               /opt/gitlab/embedded/service/gitlab-rails/.claude
   ```

DEBベースのディストリビューションは、`dpkg`がアップグレード中に所有しなくなったディレクトリを削除するため、影響を受けません。
