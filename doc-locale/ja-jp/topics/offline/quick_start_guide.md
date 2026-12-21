---
stage: Developer Experience
group: Application Lifecycle
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: インターネットアクセスがない環境で、GitLab Self-Managedインスタンスをインストール、設定、使用します。
title: オフラインのGitLab Self-Managedインスタンスをインストールする
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

これは、GitLab Self-Managedインスタンスを完全にオフラインでインストール、設定、および使用するのに役立つ手順ガイドです。

## インストール {#installation}

> [!note]
> このガイドは、サーバーがUbuntu 24.04であり、[Linuxパッケージインストール方式](../../install/package/_index.md)を使用してGitLab Enterprise Editionを実行していることを前提としています。他のサーバーの手順は異なる場合があります。このガイドでは、サーバーホストが`my-host.internal`として解決されることも前提としています（実際のサーバーのFQDNに置き換えてください）。また、必要なパッケージファイルをダウンロードするために、インターネットにアクセスできる別のサーバーを利用できることも前提としています。

<i class="fa-youtube-play" aria-hidden="true"></i>このプロセスのビデオチュートリアルは、[オフラインGitLabインストール: ダウンロードとインストール](https://www.youtube.com/watch?v=TJaq4ua2Prw)を参照してください。

### GitLabパッケージをダウンロードする {#download-the-gitlab-package}

インターネットにアクセスできる同じオペレーティングシステムタイプのサーバーを使用して、[GitLabパッケージ](../../update/package/_index.md#upgrade-with-a-downloaded-package)と関連する依存関係をダウンロードする必要があります。

オフライン環境がローカルネットワークアクセスに対応していない場合は、USBドライブなどの物理メディアを介して関連パッケージを手動で転送する必要があります。

Ubuntuでこれを実行するには、インターネットアクセスの可能なサーバーで次のコマンドを使用します。

```shell
# Download the bash script to prepare the repository
curl --silent "https://packages.gitlab.com/install/repositories/gitlab/gitlab-ee/script.deb.sh" | sudo bash

# Download the gitlab-ee package and dependencies to /var/cache/apt/archives
sudo apt-get install --download-only gitlab-ee

# Copy the contents of the apt download folder to a mounted media device
sudo cp /var/cache/apt/archives/*.deb /path/to/mount
```

### GitLabパッケージをインストールする {#install-the-gitlab-package}

前提条件: 

- オフライン環境にGitLabパッケージをインストールする前に、必要なすべての依存関係が最初にインストールされていることを確認してください。

Ubuntuを使用している場合は、`dpkg`でコピーした依存関係`.deb`パッケージをインストールできます。GitLabパッケージはまだインストールしないでください。

```shell
# Go to the physical media device
cd /path/to/mount

# Install the dependency packages
sudo dpkg -i <package_name>.deb
```

[オペレーティングシステムに関連するコマンドを使用してパッケージをインストール](../../update/package/_index.md#upgrade-with-a-downloaded-package)しますが、`EXTERNAL_URL`インストール手順の`http` URLを指定してください。インストールが完了したら、SSLを手動で設定できます。

サーバーのIPアドレスにバインドするのではなく、IP解決用のドメインを設定する必要があります。ドメインは、証明書のコモンネーム（CN）に対して安定したターゲットを提供し、長期的な解決を簡素化します。

Ubuntuの次の例では、HTTPを使用して`EXTERNAL_URL`を指定し、GitLabパッケージをインストールします。

```shell
sudo EXTERNAL_URL="http://my-host.internal" dpkg -i <gitlab_package_name>.deb
```

## SSLを有効にする {#enabling-ssl}

これらの手順に従って、新しいインスタンスのSSLを有効にします。これらの手順は、[NGINX設定でSSLを手動で設定する](https://docs.gitlab.com/omnibus/settings/ssl/#configure-https-manually)手順を反映しています。

1. `/etc/gitlab/gitlab.rb`に次の変更を加えます。

   ```ruby
   # Update external_url from "http" to "https"
   external_url "https://my-host.internal"

   # Set Let's Encrypt to false
   letsencrypt['enable'] = false
   ```

1. 自己署名証明書を生成するための適切な権限を持つ次のディレクトリを作成します。

   ```shell
   sudo mkdir -p /etc/gitlab/ssl
   sudo chmod 755 /etc/gitlab/ssl
   sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
     -subj "/CN=my-host.internal" \
     -addext "subjectAltName=DNS:my-host.internal" \
     -keyout /etc/gitlab/ssl/my-host.internal.key \
     -out /etc/gitlab/ssl/my-host.internal.crt
   ```

1. インスタンスを再設定して、変更を適用します:

   ```shell
   sudo gitlab-ctl reconfigure
   ```

## GitLabコンテナレジストリを有効にする {#enabling-the-gitlab-container-registry}

次の手順に従って、コンテナレジストリを有効にします。これらの手順は、[既存のドメインでコンテナレジストリを設定する](../../administration/packages/container_registry.md#configure-container-registry-under-an-existing-gitlab-domain)手順を反映しています。

1. `/etc/gitlab/gitlab.rb`に次の変更を加えます。

   ```ruby
   # Change registry_external_url to match external_url, but append the port 5050
   external_url "https://my-host.internal"
   registry_external_url "https://my-host.internal:5050"
   ```

1. インスタンスを再設定して、変更を適用します:

   ```shell
   sudo gitlab-ctl reconfigure
   ```

## DockerデーモンがレジストリとGitLab Runnerを信頼できるように設定する {#allow-the-docker-daemon-to-trust-the-registry-and-gitlab-runner}

[レジストリで信頼できる証明書を使用するための手順に従って](../../administration/packages/container_registry.md#configure-self-signed-certificates)、証明書をDockerデーモンに提供します。

```shell
sudo mkdir -p /etc/docker/certs.d/my-host.internal:5050

sudo cp /etc/gitlab/ssl/my-host.internal.crt /etc/docker/certs.d/my-host.internal:5050/ca.crt
```

[Runnerで信頼できる証明書を使用するための手順に従って](https://docs.gitlab.com/runner/install/docker/#installing-trusted-ssl-server-certificates)、証明書をGitLab Runner（次にインストール）に提供します。

```shell
sudo mkdir -p /etc/gitlab-runner/certs

sudo cp /etc/gitlab/ssl/my-host.internal.crt /etc/gitlab-runner/certs/ca.crt
```

## GitLab Runnerを有効にする {#enabling-gitlab-runner}

[DockerサービスとしてGitLab Runnerをインストールする手順と同様のプロセスに従って](https://docs.gitlab.com/runner/install/docker/#install-the-docker-image-and-start-the-container)、まずRunnerを登録する必要があります:

```shell
$ sudo docker run --rm -it -v /etc/gitlab-runner:/etc/gitlab-runner gitlab/gitlab-runner register
Updating CA certificates...
Runtime platform                                    arch=amd64 os=linux pid=7 revision=1b659122 version=12.8.0
Running in system-mode.

Enter the GitLab instance URL (for example, https://gitlab.com/):
https://my-host.internal
Enter the registration token:
XXXXXXXXXXX
Enter a description for the runner:
[eb18856e13c0]:
Enter tags for the runner (comma-separated):
Enter optional maintenance note for the runner:

Registering runner... succeeded                     runner=FSMwkvLZ
Please enter the executor: custom, docker, virtualbox, kubernetes, docker+machine, docker-ssh+machine, docker-ssh, parallels, shell, ssh:
docker
Please enter the default Docker image (for example, ruby:2.6):
ruby:2.6
Runner registered successfully. Feel free to start it, but if it's running already the config should be automatically reloaded!
```

次に、Runnerにいくつかの追加設定を加える必要があります。

`/etc/gitlab-runner/config.toml`に次の変更を加えます。

- Dockerソケットをボリューム`volumes = ["/var/run/docker.sock:/var/run/docker.sock", "/cache"]`に追加
- `pull_policy = "if-not-present"`をexecutorの設定に追加

これでRunnerを起動できます:

```shell
sudo docker run -d --restart always --name gitlab-runner -v /etc/gitlab-runner:/etc/gitlab-runner -v /var/run/docker.sock:/var/run/docker.sock gitlab/gitlab-runner:latest
90646b6587127906a4ee3f2e51454c6e1f10f26fc7a0b03d9928d8d0d5897b64
```

### ホストOSに対してレジストリを認証する {#authenticating-the-registry-against-the-host-os}

[Dockerレジストリ認証ドキュメント](https://distribution.github.io/distribution/about/insecure/#docker-still-complains-about-the-certificate-when-using-authentication)に記載されているように、特定のバージョンのDockerでは、OSレベルで証明書チェーンを信頼する必要があります。

Ubuntuの場合、`update-ca-certificates`を使用します。

```shell
sudo cp /etc/docker/certs.d/my-host.internal\:5050/ca.crt /usr/local/share/ca-certificates/my-host.internal.crt

sudo update-ca-certificates

sudo systemctl restart docker
```

うまくいけば、次のように表示されます。

```plaintext
1 added, 0 removed; done.
Running hooks in /etc/ca-certificates/update.d...
done.
```

### バージョンチェックとService Pingを無効にする {#disable-version-check-and-service-ping}

オフラインインスタンスが`version.gitlab.com`に接続しないようにします。

GitLab 17.10から19.5では、**バージョンチェックを有効にする**をクリアしても、バージョンチェックは停止しません。[マージリクエスト261398](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261398)は、GitLab 19.6でこの問題を修正します。

オフラインインスタンスが`version.gitlab.com`に接続しないようにするには:

1. [バージョンチェックを無効にします](../../administration/settings/usage_statistics.md#enable-or-disable-version-check)。
1. [Service Pingを無効にします](../../administration/settings/usage_statistics.md#enable-or-disable-service-ping)。

オフラインライセンスを使用している場合、Service Pingを無効にすると、インスタンスはService Pingを送信しなくなります。別のライセンスを使用している場合、インスタンスは引き続きそれを送信する可能性があります。

### Runnerのバージョン管理を無効にする {#disable-runner-version-management}

Runnerのバージョン管理では、GitLabから最新のRunnerバージョンを取得して、[環境内のどのRunnerが古くなっているかを判断](../../ci/runners/runners_scope.md#determine-which-runners-need-to-be-upgraded)します。オフライン環境では、[Runnerバージョン管理を無効にする](../../administration/settings/continuous_integration.md#control-runner-version-management)必要があります。

### NTPを設定する {#configure-ntp}

Gitaly Cluster (Praefect)は、`pool.ntp.org`にアクセスできることを前提としています。`pool.ntp.org`にアクセスできない場合は、GitalyおよびPraefectサーバーで[呼び出すタイムサーバー設定をカスタマイズ](../../administration/gitaly/praefect/configure.md#customize-time-server-setting)して、アクセス可能なNTPサーバーを使用できるようにします。

オフラインインスタンスでは、[GitLab GeoチェックRakeタスク](../../administration/geo/replication/troubleshooting/common.md#can-geo-detect-the-current-site-correctly)は`pool.ntp.org`を使用するため、常に失敗します。このエラーは無視できますが、[回避する方法の詳細](../../administration/geo/replication/troubleshooting/common.md#message-machine-clock-is-synchronized--exception)をお読みください。

## インスタンスがデフォルトで接続するホスト {#hosts-that-an-instance-contacts-by-default}

{{< history >}}

- オフラインライセンスが有効な場合、課金対象の使用状況イベントは`billing.prdsub.gitlab.net`に送信されなくなりました。GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/258078)。

{{< /history >}}

デフォルトでは、インターネットアクセスがない、または送信が制御されているGitLabインスタンスは、以下の表に記載されているホストへの接続を試みます。

この表を使用して、次のことを行います:

- ネットワークの許可リストを構築する場合は、許可するホストを決定します。
- インスタンスがホストへの接続を停止する設定を確認します。

GitLab Duoと[パッケージメタデータデータベース](#enabling-the-package-metadata-database)は、追加のホストに接続します。

| ホスト | 送信元 | 停止するための設定 | オフラインライセンスで停止 |
|------|---------|-----------------------|-------------------------------|
| `events.gitlab.net` | [イベント追跡](../../administration/settings/event_data.md)。 | **イベント追跡を有効にする**をクリアします。[^events] | {{< no >}} |
| `observe.gitlab.com` | GitLab Ultimateでは、1分ごとに実行されるバックグラウンドジョブが、可観測性アラートを取得します。 | **クラウドの可観測性アラートを取得する**をクリアします。[^observe] | {{< no >}} |
| `billing.prdsub.gitlab.net` | GitLabが課金対象の使用状況イベントを発行する際。 | なし。**イベント追跡を有効にする**は適用されません。 | {{< yes >}} |
| `version.gitlab.com` | バージョンチェックとService Ping。 | **バージョンチェックを有効にする**と**Service Pingを有効にする**をクリアします。例外については、[バージョンチェックとService Pingを無効にする](#disable-version-check-and-service-ping)を参照してください。 | {{< no >}} |
| `snowplowstg.trx.gitlab.net` | Service Pingは、ペイロードを生成する際にこのホストに接続テストリクエストを送信します。 | **Service Pingを有効にする**をクリアします。例外については、[バージョンチェックとService Pingを無効にする](#disable-version-check-and-service-ping)を参照してください。 | {{< no >}} |
| `gitlab.com` | 登録済みのRunnerがインスタンスに接続した際のRunnerバージョン管理。 | [Runnerバージョン管理を無効にする](#disable-runner-version-management)を参照してください。 | {{< no >}} |
| `storage.googleapis.com` | 依存関係スキャンを含むライセンスでは、1時間ごとに実行されるバックグラウンドジョブがCVEエンリッチメントデータをダウンロードします。このデータは、脆弱性の検出結果の[リスク評価](../../user/application_security/vulnerabilities/risk_assessment_data.md)に使用されます。[パッケージメタデータデータベース](#enabling-the-package-metadata-database)のアドバイザリ同期もこのホストを使用します。 | なし。**同期するパッケージレジストリメタデータ**はアドバイザリ同期を停止しますが、このダウンロードは停止しません。代わりにローカルコピーからデータを読み取るには、[オフラインインスタンス用のパッケージメタデータデータベース](package-metadata-database.md)を参照してください。 | {{< no >}} |

[^events]: セルフホストモデルがインスタンスに設定されていない限り、GitLab Duoイベントは引き続き送信されます。手順については、[イベントレベルのデータ収集を有効または無効にする](../../administration/settings/event_data.md#enable-or-disable-event-level-data-collection)を参照してください。
[^observe]: **管理者** > **設定** > **ネットワーク**の下に**クラウドの可観測性アラートを取得する**が表示されない場合は、[アプリケーション設定API](../../api/settings.md#update-application-settings)を使用して`fetch_observability_alerts_from_cloud`を`false`に設定してください。

ホスト名が`gitlab`で始まり`.test`で終わるGitLabインスタンスは、代わりに次のものを送信します:

- イベントは`events-stg.gitlab.net`に送信されます。
- 課金対象の使用状況イベントは`billing.stgsub.gitlab.net`に送信されます。

GitLab 19.5以降では、`CUSTOMER_PORTAL_URL`環境変数がステージングのCustomers Portalを指しているインスタンスも同様です。詳細については、[マージリクエスト256115](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256115)を参照してください。

## パッケージメタデータデータベースを有効にする {#enabling-the-package-metadata-database}

[継続的脆弱性スキャン](../../user/application_security/continuous_vulnerability_scanning/_index.md)と[CycloneDXファイルのライセンススキャン](../../user/compliance/license_scanning_of_cyclonedx_files/_index.md)は、パッケージメタデータデータベースを読み取ります。オフラインインスタンスはこれをダウンロードできないため、インターネットにアクセスできるマシンでダウンロードし、インスタンスにコピーする必要があります。

- データベースが保持する内容と、お使いのGitLabバージョンが読み取るデータ形式バージョンについては、[パッケージメタデータデータベース](../../user/application_security/detect/package-metadata-database.md)を参照してください。
- ダウンロードとコピーの手順については、[オフラインインスタンス用のパッケージメタデータデータベース](package-metadata-database.md)を参照してください。
