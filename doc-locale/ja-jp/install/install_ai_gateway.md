---
stage: AI Platform
group: AI Core Infra
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLabと言語モデルの間に配置する独自のAIゲートウェイです。
title: セルフホストAIゲートウェイ
---

AIゲートウェイは、AIネイティブなGitLab Duo機能へのアクセスを提供する2つのサービスを組み合わせたものです:

- AIゲートウェイサービス
- [GitLab Duo Agent Platformサービス](../user/duo_agent_platform/_index.md)

## 認証とJSON Web Tokens（JWT） {#authentication-and-json-web-tokens-jwt}

GitLab Duo機能にアクセスするため、AIゲートウェイはJWTを使用して、GitLabインスタンス上の認証済みユーザーからのリクエストであることを認証します。お使いのGitLabインスタンスがトークンをリクエストすると、サービスはリクエストを認証する短期間有効な署名済みトークンを発行します。

独自のAIゲートウェイをホストする場合、署名キーペアを生成し、キーを環境変数としてサービスに渡す必要があります。

各サービスは独自のキーペアを使用します:

- AIゲートウェイは、GitLab Duoコード提案やGitLab Duo Chatなどの機能に`AIGW_SELF_SIGNED_JWT__SIGNING_KEY`および`AIGW_SELF_SIGNED_JWT__VALIDATION_KEY`を使用します。
- GitLab Duo Agent Platformサービスは`DUO_WORKFLOW_SELF_SIGNED_JWT__SIGNING_KEY`および`DUO_WORKFLOW_SELF_SIGNED_JWT__VALIDATION_KEY`を使用します。

各ペアは次のロールを提供します:

- 署名キーは、サービスが発行するトークンに署名します。
- 検証キーは、キーのローテーション中にトークンを検証し、以前のキーで署名されたトークンが期限切れになるまで有効なままであることを保証します。

キーペアの両方のキーは、PEM形式のRSA 2048ビット秘密キーである必要があります。これらのキーが不足している場合、サービスはトークンに署名できず、リクエストはトークン作成エラーで失敗します。

AIゲートウェイは、GitLabインスタンスがCloud Connectorキーで署名したトークンも検証し、インスタンスの公開鍵をキャッシュします。認証に失敗せずにCloud Connectorキーをローテーションする方法については、[Cloud Connectorキーのローテーション](../administration/gitlab_duo_self_hosted/offline_deployment.md#rotate-the-cloud-connector-key)を参照してください。

## Dockerを使用してインストールする {#install-by-using-docker}

AIゲートウェイのDockerイメージには、必要なコードと依存関係がすべて1つのコンテナに含まれています。

前提条件: 

- [Docker](https://docs.docker.com/engine/install/)などのDockerコンテナエンジンをインストールします。
- ネットワークでアクセス可能な有効なホスト名を使用します。`localhost`は使用しないでください。
- `linux/amd64`アーキテクチャ用に約340 MB（圧縮済み）、および最低512 MBのRAMがあることを確認します。
- コンテナが`ai_gateway`および`duo-workflow-service`サービス用に少なくとも2つのCPUにアクセスできることを確認します。
- JWT署名キーを生成します:
  - GitLab Duo Agent Platformの場合:

    ```shell
    openssl genrsa -out duo_workflow_jwt.key 2048
    openssl genrsa -out duo_workflow_validation.key 2048
    ```

  - AIゲートウェイの場合（Duo Chatなどの機能に必要）:

    ```shell
    openssl genrsa -out aigw_signing.key 2048
    openssl genrsa -out aigw_validation.key 2048
    ```

  > [!warning]
  > 生成されたすべてのキーファイルを安全に保管し、公開しないでください。これらのキーはJWTの署名に使用され、機密性の高い認証情報として扱われる必要があります。

特にヘビーユースの場合、パフォーマンスを向上させるために、最小要件よりも多くのディスク領域、メモリ、およびリソースを割り当てることを検討してください。RAMとディスク容量が増えると、ピーク時のAIゲートウェイの効率性が向上します。

AIゲートウェイにはGPUは不要です。

### AIゲートウェイイメージ {#ai-gateway-images}

#### 標準イメージ {#standard-images}

標準AIゲートウェイイメージは、次の場所で入手できます:

- コンテナレジストリ: [Stable](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/container_registry/3809284?orderBy=PUBLISHED_AT&search%5B%5D=self-hosted)
- DockerHub: [Stable](https://hub.docker.com/r/gitlab/model-gateway/tags)

DockerHubはコンテナレジストリをミラーリングしています。制限されたネットワークではDockerHubにアクセスできない場合があるため、代わりにコンテナレジストリからプルしてください。

GitLabバージョンが`vX.Y.*-ee`の場合、最新の`self-hosted-vX.Y.*-ee`タグが付いたAIゲートウェイイメージを使用します。例: 

- GitLabが`v18.2.1-ee`で、AIゲートウェイイメージに`self-hosted-v18.2.0-ee`、`self-hosted-v18.2.1-ee`、`self-hosted-v18.2.2-ee`のバージョンがある場合は、`self-hosted-v18.2.2-ee`を使用します。
- GitLabが`v18.2.1-ee`で、AIゲートウェイイメージにバージョン`self-hosted-v18.2.0-ee`のみがある場合は、`self-hosted-v18.2.0-ee`を使用します。

`self-hosted-vX.Y.Z-ee`タグはすべて安定版リリースです。リリースの全一覧については、AIゲートウェイプロジェクトの[タグ](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/tags?search=self-hosted)、またはコンテナレジストリを参照してください。このプロジェクトには`v1.x.y`タグとリリースもあります。これらのタグは`main`ブランチから自動的に作成され、GitLabのバージョンには関連付けられていません。セルフホストインストールにはこれらを使用しないでください。

AIゲートウェイのパッチバージョンはGitLabのパッチバージョンとは独立してリリースされるため、両コンポーネントのパッチ番号は関連していません。セキュリティ修正を含む一部のAIゲートウェイのリリースは、GitLabのパッチリリース投稿で発表されます。ほとんどのAIゲートウェイのリリースは発表されないため、コンテナレジストリにはリリース投稿で言及されているよりも多くのバージョンが含まれます。

個々の`self-hosted-vX.Y.Z-ee`タグには変更履歴が存在しません。あるリリースに何が含まれているかを確認するには、そのタグを同じ`X.Y`バージョンの前のタグと比較してください。

新しいリリースの通知を受け取るには、[タグフィード](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/tags?format=atom&search=self-hosted)をフィードリーダーに追加してください。

詳細については、[セルフホスト型AIゲートウェイのリリースプロセス](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/blob/main/docs/delivery/release.md)を参照してください。

> [!note]
> 夜間ビルドでは、下位互換性は保証されません。明示的なバージョンタグが付いた安定したリリースを常に使用します。

#### FIPS検証済みイメージ {#fips-validated-images}

FIPS 140-3検証済み暗号化を必要とする環境では、FIPS検証済みAIゲートウェイイメージを使用します。このイメージはRed Hat UBI 9上に構築されており、CMVP検証済みの[Red Hat OpenSSL FIPSプロバイダー](https://access.redhat.com/compliance/fips)を使用しています。

FIPS検証済みAIゲートウェイイメージは、次の場所で入手できます:

- コンテナレジストリ: [Stable](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/container_registry/9518478)
- DockerHub: [Stable](https://hub.docker.com/r/gitlab/model-gateway-self-hosted-fips/tags)

標準イメージと同じバージョンタグ形式（`self-hosted-vX.Y.Z-ee`）を使用します。

FIPS検証済みコンテナを起動するには、[Docker実行コマンド](#start-a-container-from-the-image)のイメージ参照をFIPSイメージに置き換えます:

```shell
registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway/self-hosted-fips:<ai-gateway-tag>
```

#### イメージ署名の検証 {#verify-image-signatures}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/merge_requests/6439)されました。

{{< /history >}}

コンテナレジストリ内のタグ付けされた`self-hosted-fips`イメージは、[キーレス署名](../ci/yaml/signing_examples.md)を使用して[Cosign](https://docs.sigstore.dev/quickstart/quickstart-cosign/)で署名されています。署名の識別情報は、そのイメージを生成したCI/CD設定であるため、GitLabは署名キーを公開しません。

イメージを検証するには、次のコマンドを実行します:

```shell
cosign verify \
  --certificate-oidc-issuer https://gitlab.com \
  --certificate-identity "https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist//.gitlab-ci.yml@refs/tags/<ai-gateway-tag>" \
  registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway/self-hosted-fips:<ai-gateway-tag>
```

`.gitlab-ci.yml`の前の二重スラッシュが必要です。

署名はイメージの隣に`sha256-<digest>.sig`タグとして保存されます。リリースタグのみをコピーするミラーは署名をコピーしません。イメージとその署名をコピーするには、`cosign copy`を使用してください。

> [!note]
> DockerHubミラーおよび標準イメージは署名されていません。

### イメージからコンテナを起動する {#start-a-container-from-the-image}

1. コンテナを起動するには、次のコマンドを実行します:

   ```shell
   docker run -d -p 5052:5052 -p 50052:50052 \
    -e AIGW_GITLAB_URL=<your_gitlab_instance> \
    -e AIGW_GITLAB_API_URL=<your_gitlab_instance>/api/v4/ \
    -e AIGW_SELF_SIGNED_JWT__SIGNING_KEY="$(cat aigw_signing.key)" \
    -e AIGW_SELF_SIGNED_JWT__VALIDATION_KEY="$(cat aigw_validation.key)" \
    -e DUO_WORKFLOW_AUTH__ENABLED="true" \
    -e DUO_WORKFLOW_SELF_SIGNED_JWT__SIGNING_KEY="$(cat duo_workflow_jwt.key)" \
    -e DUO_WORKFLOW_SELF_SIGNED_JWT__VALIDATION_KEY="$(cat duo_workflow_validation.key)" \
    registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway:<ai-gateway-tag>
   ```

   次のプレースホルダーを置き換えます:

   - `<your_gitlab_instance>`: お使いのGitLabインスタンスのURL（例: `https://gitlab.example.com`）。
   - `<ai-gateway-tag>`: お使いのGitLabインスタンスに一致するバージョン。GitLabバージョンが`vX.Y.0`の場合、`self-hosted-vX.Y.0-ee`を使用します。

   コンテナホストから`http://localhost:5052`にアクセスすると、`{"error":"No authorization header presented"}`が返されるはずです。

1. ポート`5052`および`50052`がホストからコンテナに転送されていることを確認します。ポート`5052`は、AIゲートウェイのHTTP通信を処理します。ポート`50052`は、GitLab Duo Agent PlatformサービスのgRPC通信を処理します。
1. オフラインライセンスを使用するGitLabインスタンスの場合、AIGWコンテナで`-e DUO_WORKFLOW_AUTH__OIDC_CUSTOMER_PORTAL_URL=<your_gitlab_instance>`および`-e AIGW_CUSTOMER_PORTAL_URL=<your_gitlab_instance>`を設定します。この設定では:
   - GitLab Duo Workflow ServiceがローカルのGitLabインスタンスに対してのみ認証するように強制します。
   - 到達不能なCustomersDot呼び出しによって発生する20秒の遅延を解消します。

   インスタンスでのGitLab Duoの使用状況を記録するには、[GitLabインスタンスへの課金イベントの送信](#send-billing-events-to-an-offline-gitlab-instance)も行ってください。

1. [AIゲートウェイ](../administration/gitlab_duo_self_hosted/configure_duo_features.md#configure-access-to-the-local-ai-gateway) URLと[GitLab Duo Agent Platformサービス](../administration/gitlab_duo_self_hosted/configure_duo_features.md#configure-access-to-the-gitlab-duo-agent-platform) URLを構成します。
1. オプション。GitLab Duo Agent PlatformエンドポイントでTLSを使用している場合:
   1. 右上隅で、**管理者**を選択します。
   1. **GitLab Duo** > **設定の変更**を選択します。
   1. **GitLab Duo Agent PlatformサービスでTLSを使用する**チェックボックスを選択します。

### ネットワークアクセスを制限する {#restrict-network-access}

システムを強化するために、次のネットワーク構成を行います:

- AIゲートウェイコンテナの送信ネットワークアクセスを制限します。
- コンテナからの他のすべての送信トラフィックをブロックします。

AIゲートウェイは、次の送信アクセスを必要とします。これらをネットワーク制限の例外として含めることを確認します:

- お使いのGitLabインスタンス（`AIGW_GITLAB_URL`）。
- 構成済みのAIモデルプロバイダーエンドポイント（例: Anthropic、Gemini Enterprise Agent Platform、またはAzure OpenAI）。
- オフラインライセンスを使用しない限り、ライセンス検証のための`customers.gitlab.com`。

> [!warning]
> 適用する前に、非本番環境でファイアウォールルールをテストします。厳しすぎるルールは、AIゲートウェイの機能を損なう可能性があります。

Linuxホストでの送信アクセスを制限するには、`DOCKER-USER`チェーンで`iptables`ルールを使用します。詳細については、[Dockerパケットフィルタリングとファイアウォール](https://docs.docker.com/engine/network/packet-filtering-firewalls/)を参照してください。

## DockerとNGINXおよびSSLを設定する {#set-up-docker-with-nginx-and-ssl}

> [!note]
> NGINXまたはCaddyをリバースプロキシとしてデプロイするこの方法は、[イシュー455854](https://gitlab.com/gitlab-org/gitlab/-/issues/455854)が実装されるまでのSSLをサポートするための暫定的な回避策です。

AIゲートウェイインスタンスでSSLを使用するには、以下を使用します:

- Docker
- リバースプロキシとしてのNGINX
- Let's Encrypt（SSL証明書用）

NGINXは外部クライアントとの安全な接続を管理します。受信HTTPSリクエストを復号化してから、AIゲートウェイに渡します。

前提条件: 

- DockerとDocker Composeがインストール済み
- 登録および構成済みのドメイン名

### 構成ファイルを作成する {#create-configuration-files}

作業ディレクトリに次のファイルを作成することから始めます。

1. `nginx.conf`: 

   ```nginx
   user  nginx;
   worker_processes  auto;
   error_log  /var/log/nginx/error.log warn;
   pid        /var/run/nginx.pid;
   events {
       worker_connections  1024;
   }
   http {
       include       /etc/nginx/mime.types;
       default_type  application/octet-stream;
       log_format  main  '$remote_addr - $remote_user [$time_local] "$request" '
                         '$status $body_bytes_sent "$http_referer" '
                         '"$http_user_agent" "$http_x_forwarded_for"';
       access_log  /var/log/nginx/access.log  main;
       sendfile        on;
       keepalive_timeout  65;
       include /etc/nginx/conf.d/*.conf;
   }
   ```

1. `default.conf`: 

   ```nginx
   # nginx/conf.d/default.conf
   server {
       listen 80;
       server_name _;

       # Forward all requests to the AI Gateway
       location / {
           proxy_pass http://gitlab-ai-gateway:5052;
           # proxy_read_timeout is the longest allowed idle gap between response chunks,
           # not the total response time. Reasoning models can pause for minutes before responding.
           proxy_read_timeout 300s;
           proxy_connect_timeout 75s;
           proxy_buffering off;
       }
   }

   server {
       listen 443 ssl;
       server_name _;

       # SSL configuration
       ssl_certificate /etc/nginx/ssl/server.crt;
       ssl_certificate_key /etc/nginx/ssl/server.key;

       # Configuration for self-signed certificates
       ssl_verify_client off;
       ssl_protocols TLSv1.2 TLSv1.3;
       ssl_ciphers HIGH:!aNULL:!MD5;
       ssl_prefer_server_ciphers on;
       ssl_session_cache shared:SSL:10m;
       ssl_session_timeout 10m;

       # Proxy headers
       proxy_set_header Host $host;
       proxy_set_header X-Real-IP $remote_addr;
       proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
       proxy_set_header X-Forwarded-Proto $scheme;

       # WebSocket support (if needed)
       proxy_http_version 1.1;
       proxy_set_header Upgrade $http_upgrade;
       proxy_set_header Connection "upgrade";

       # Forward all requests to the AI Gateway
       location / {
           proxy_pass http://gitlab-ai-gateway:5052;
           # proxy_read_timeout is the longest allowed idle gap between response chunks,
           # not the total response time. Reasoning models can pause for minutes before responding.
           proxy_read_timeout 300s;
           proxy_connect_timeout 75s;
           proxy_buffering off;
       }
   }
   ```

1. `grpc-nginx.conf`: 

```nginx
# Configuration for Duo Agent Platform with TLS
events {
    worker_connections 1024;
}

http {
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';

    access_log /var/log/nginx/access.log main;
    error_log /var/log/nginx/error.log debug;

    upstream grpcservers {
        server gitlab-ai-gateway:50052;
    }

    server {
        listen 8443 ssl;
        http2 on;

        ssl_certificate /etc/nginx/ssl/server.crt;
        ssl_certificate_key /etc/nginx/ssl/server.key;

        ssl_protocols TLSv1.2 TLSv1.3;
        ssl_ciphers HIGH:!aNULL:!MD5;
        ssl_prefer_server_ciphers on;

        location / {
            grpc_pass grpc://grpcservers;
            grpc_set_header Host $host;
        }
    }
}
```

### Let's Encryptを使用してSSL証明書を設定する {#set-up-ssl-certificate-by-using-lets-encrypt}

SSL証明書を設定するには:

- DockerベースのNGINXサーバーの場合、Certbotは[Let's Encrypt証明書を実装する自動化された方法](https://phoenixnap.com/kb/letsencrypt-docker)を提供します。
- または、[Certbotの手動インストール](https://eff-certbot.readthedocs.io/en/stable/using.html#manual)を使用することもできます。

### 環境ファイルを作成する {#create-an-environment-file}

JWT署名および検証キーを保存するための`.env`ファイルを作成します:

```shell
echo "AIGW_SELF_SIGNED_JWT__SIGNING_KEY=\"$(cat aigw_signing.key)\"" > .env
echo "AIGW_SELF_SIGNED_JWT__VALIDATION_KEY=\"$(cat aigw_validation.key)\"" >> .env
echo "DUO_WORKFLOW_SELF_SIGNED_JWT__SIGNING_KEY=\"$(cat duo_workflow_jwt.key)\"" >> .env
echo "DUO_WORKFLOW_SELF_SIGNED_JWT__VALIDATION_KEY=\"$(cat duo_workflow_validation.key)\"" >> .env
```

### Docker Composeファイルを作成する {#create-a-docker-compose-file}

次に、`docker-compose.yaml`ファイルを作成します。

```yaml
services:
  nginx-proxy:
    image: nginx:alpine
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - /path/to/nginx.conf:/etc/nginx/nginx.conf:ro
      - /path/to/default.conf:/etc/nginx/conf.d/default.conf:ro
      - /path/to/fullchain.pem:/etc/nginx/ssl/server.crt:ro
      - /path/to/privkey.pem:/etc/nginx/ssl/server.key:ro
    networks:
      - proxy-network
    depends_on:
      - gitlab-ai-gateway

grpc-proxy:
    image: nginx:alpine
    ports:
      - "8443:8443"
    volumes:
      - /path/to/grpc-nginx.conf:/etc/nginx/nginx.conf:ro
      - /path/to/fullchain.pem:/etc/nginx/ssl/server.crt:ro
      - /path/to/privkey.pem:/etc/nginx/ssl/server.key:ro
    networks:
      - proxy-network
    depends_on:
      - gitlab-ai-gateway
    restart: always

  gitlab-ai-gateway:
    image: registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway:<ai-gateway-tag>
    ports:
      - "50052:50052" # Agent Platform gRPC exposed to the host
    expose:
      - "5052" # Only exposed internally to the proxy network
    environment:
      - AIGW_GITLAB_URL=<your_gitlab_instance>
      - AIGW_GITLAB_API_URL=https://<your_gitlab_domain>/api/v4/
    env_file:
      - .env
    networks:
      - proxy-network
    restart: always

networks:
  proxy-network:
    driver: bridge
```

### デプロイと検証 {#deploy-and-validate}

ソリューションをデプロイして検証するには:

1. `nginx`と`AIGW`コンテナを起動し、それらが実行中であることを確認します:

   ```shell
   docker compose up
   docker ps
   ```

1. GitLabインスタンスがAIゲートウェイにアクセスするように[構成](../administration/gitlab_duo_self_hosted/configure_duo_features.md#configure-access-to-the-local-ai-gateway)します。
1. GitLabインスタンスが[GitLab Duo Agent Platformサービス](../administration/gitlab_duo_self_hosted/configure_duo_features.md#configure-access-to-the-gitlab-duo-agent-platform)のURLにアクセスするように構成します。
1. ヘルスチェックを実行し、AIゲートウェイとAgent Platformの両方にアクセスできることを確認します。

## Helmチャートを使用してインストールする {#install-by-using-helm-chart}

前提条件: 

- 以下が必要です:
  - DNSレコードを追加できる、所有しているドメイン。
  - Kubernetesクラスター。
  - `kubectl`の動作するインストール。
  - Helmバージョンv3.11.0以降の動作するインストール。

詳細については、[GKEまたはEKSでGitLabチャートをテストする](https://docs.gitlab.com/charts/quickstart/)を参照してください。

### AIゲートウェイHelmリポジトリを追加する {#add-the-ai-gateway-helm-repository}

AIゲートウェイHelmリポジトリをHelm設定に追加します:

```shell
helm repo add ai-gateway \
https://gitlab.com/api/v4/projects/gitlab-org%2fcharts%2fai-gateway-helm-chart/packages/helm/devel
```

### AIゲートウェイをインストールする {#install-the-ai-gateway}

1. `ai-gateway`ネームスペースを作成します:

   ```shell
   kubectl create namespace ai-gateway
   ```

1. AIゲートウェイとGitLab Duo Agent Platformサービスを公開する予定のドメイン用の証明書を生成します。
1. 以前に作成したネームスペースにTLSシークレットを作成します:

   ```shell
   kubectl -n ai-gateway create secret tls ai-gateway-tls --cert="<path_to_cert>" --key="<path_to_cert_key>"
   ```

1. JWT署名キーを生成し、同じネームスペース内のシークレットに保存します:

   ```shell
   openssl genrsa -out aigw_signing.key 2048
   openssl genrsa -out aigw_validation.key 2048
   openssl genrsa -out duo_workflow_jwt.key 2048
   openssl genrsa -out duo_workflow_validation.key 2048

   kubectl -n ai-gateway create secret generic ai-gateway-jwt \
     --from-file=aigw_signing.key \
     --from-file=aigw_validation.key \
     --from-file=duo_workflow_jwt.key \
     --from-file=duo_workflow_validation.key
   ```

1. [チャートのパッケージレジストリ](https://gitlab.com/gitlab-org/charts/ai-gateway-helm-chart/-/packages)にある最新パッケージのバージョン番号を取得します。
1. AIゲートウェイがAPIにアクセスするには、GitLabインスタンスの場所を知っている必要があります。Ingress、gRPC Ingress、JWTキーの値とともに`gitlab.url`と`gitlab.apiUrl`を次のように設定します:

   ```shell
   helm repo add ai-gateway \
     https://gitlab.com/api/v4/projects/gitlab-org%2fcharts%2fai-gateway-helm-chart/packages/helm/devel
   helm repo update

   helm upgrade --install ai-gateway \
     ai-gateway/ai-gateway \
     --version <latest-package-in-registery> \
     --namespace=ai-gateway \
     --set="image.tag=<ai-gateway-image-version>" \
     --set="gitlab.url=https://<your_gitlab_domain>" \
     --set="gitlab.apiUrl=https://<your_gitlab_domain>/api/v4/" \
     --set "ingress.enabled=true" \
     --set "ingress.hosts[0].host=<your_gateway_domain>" \
     --set "ingress.hosts[0].paths[0].path=/" \
     --set "ingress.hosts[0].paths[0].pathType=ImplementationSpecific" \
     --set "ingress.tls[0].secretName=ai-gateway-tls" \
     --set "ingress.tls[0].hosts[0]=<your_gateway_domain>" \
     --set="ingress.className=nginx" \
     --set "ingress.gitlabIngressEnabled=false" \
     --set "grpcIngress.hosts[0].host=<your_gateway_grpc_domain>" \
     --set "grpcIngress.hosts[0].paths[0].path=/" \
     --set "grpcIngress.hosts[0].paths[0].pathType=Prefix" \
     --set "grpcIngress.tls[0].secretName=ai-gateway-tls" \
     --set "grpcIngress.tls[0].hosts[0]=<your_gateway_grpc_domain>" \
     --set "grpc-tls-proxy.enabled=true" \
     --set "grpc-tls-proxy.tlsSecretName=ai-gateway-tls" \
     --set "grpc-tls-proxy.upstream.host=ai-gateway" \
     --set "aigwSigningKey.secret=ai-gateway-jwt" \
     --set "aigwSigningKey.key=aigw_signing.key" \
     --set "aigwValidationKey.secret=ai-gateway-jwt" \
     --set "aigwValidationKey.key=aigw_validation.key" \
     --set "duoWorkflowSigningKey.secret=ai-gateway-jwt" \
     --set "duoWorkflowSigningKey.key=duo_workflow_jwt.key" \
     --set "duoWorkflowValidationKey.secret=ai-gateway-jwt" \
     --set "duoWorkflowValidationKey.key=duo_workflow_validation.key" \
     --timeout=300s --wait --wait-for-jobs
   ```

   このチャートは、`ingress.gitlabIngressEnabled`が`false`の場合にのみIngressをレンダリングします。gRPC Ingressは、チャートのTLSプロキシを介してGitLab Duo Agent Platformサービスを提供します。`grpc-tls-proxy.upstream.host`は、AIゲートウェイサービスの名前である必要があり、このコマンドのリリース名では`ai-gateway`となります。

   オフラインライセンスを使用し、インターネットアクセスのないオフライン環境の場合は、`--timeout=300s`の前に、次の値もコマンドに追加してください:

   ```shell
     --set "extraEnvironmentVariables[0].name=AIGW_CUSTOMER_PORTAL_URL" \
     --set "extraEnvironmentVariables[0].value=https://<your_gitlab_domain>" \
     --set "extraEnvironmentVariables[1].name=LITELLM_LOCAL_MODEL_COST_MAP" \
     --set-string "extraEnvironmentVariables[1].value=True" \
     --set "grpc-tls-proxy.image.repository=<your_internal_registry>/nginx" \
   ```

   このチャートはすでに`DUO_WORKFLOW_AUTH__OIDC_CUSTOMER_PORTAL_URL`を`gitlab.url`に設定しています。インターネットアクセスがない場合、`LITELLM_LOCAL_MODEL_COST_MAP`は`True`である必要があります。そうしないと、LiteLLMは起動時に`raw.githubusercontent.com`からのダウンロードを再試行し、AIゲートウェイが接続を受け入れる前にliveness probeがポッドを再起動します。

   コマンドを実行する前に、TLSプロキシの`nginx:alpine`イメージを`<your_internal_registry>/nginx`にミラーリングしてください。

   インスタンスでのGitLab Duoの使用状況を記録するには、[GitLabインスタンスへの課金イベントの送信](#send-billing-events-to-an-offline-gitlab-instance)も行ってください。

`image.tag`として使用できるAIゲートウェイバージョンのリストは、[コンテナレジストリ](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/container_registry/3809284?orderBy=PUBLISHED_AT&search%5B%5D=self-hosted)で見つけることができます。

このステップでは、すべてのリソースが割り当てられ、AIゲートウェイが起動するまでに数秒かかる場合があります。

既存の`nginx` Ingressコントローラーが別のネームスペースでサービスを提供しない場合、AIゲートウェイ用に独自のIngressコントローラーを設定する必要があることがあります。マルチネームスペースデプロイメント用にIngressが正しく設定されていることを確認してください。

`ai-gateway` Helmチャートのバージョンについては、`helm search repo ai-gateway --versions`を使用して適切なチャートバージョンを見つけます。

ポッドが起動して実行されるのを待ちます:

```shell
kubectl wait pod \
  --all \
  --for=condition=Ready \
  --namespace=ai-gateway \
  --timeout=300s
```

ポッドが起動して実行されたら、IP IngressとDNSレコードを設定できます。

## オフラインGitLabインスタンスへの課金イベントの送信 {#send-billing-events-to-an-offline-gitlab-instance}

{{< history >}}

- GitLab 19.5で`local_billing_persistence`[機能フラグ](../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259290)されました。デフォルトでは有効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

オフライン環境では、AIゲートウェイはインターネット上のGitLab課金コレクターに到達できません。代わりに、GitLab Duoの課金イベントをGitLabインスタンスに送信するようAIゲートウェイを設定します。これにより、使用状況がローカルに記録されます。

AIゲートウェイは、サービスアカウントに属するパーソナルアクセストークンを使用してGitLabインスタンスに対して認証します。通常のユーザーに属するトークンは拒否されます。

前提条件: 

- 管理者アクセス権があること。
- オフラインライセンスを使用するGitLabインスタンス。

GitLabインスタンスに課金イベントを送信するには、次の手順を実行します:

1. [インスタンスサービスアカウントを作成します](../user/profile/service_accounts.md#create-a-service-account)。
1. [`ai_features`スコープ](../security/tokens/access_token_scopes.md)を使用して[サービスアカウント用のパーソナルアクセストークンを作成します](../user/profile/service_accounts.md#create-a-personal-access-token-for-a-service-account)。
1. AIゲートウェイで、次の環境変数を設定します:

   - `AIGW_BILLING_EVENT__ENABLED`: `true`。
   - `AIGW_BILLING_EVENT__ENDPOINT`: `https://<your_gitlab_domain>/api/v4/ai/billable_usage/events`。
   - `AIGW_BILLING_EVENT__API_KEY`: サービスアカウントのパーソナルアクセストークン。

   Dockerデプロイメントの場合は、`-e`を使用して変数を渡します:

   ```shell
   -e AIGW_BILLING_EVENT__ENABLED=true \
   -e AIGW_BILLING_EVENT__ENDPOINT=https://<your_gitlab_domain>/api/v4/ai/billable_usage/events \
   -e AIGW_BILLING_EVENT__API_KEY=<service_account_token> \
   ```

   GitLab Helmチャートデプロイメントの場合は、変数を`extraEnvironmentVariables`に追加します。トークンは、`values.yaml`ファイルにプレーンテキストで保存するのではなく、Kubernetes Secretsに保存してください。

1. AIゲートウェイを再起動します。

## 自己署名SSL証明書を使用してGitLabインスタンスまたはモデルエンドポイントに接続する {#connect-to-a-gitlab-instance-or-model-endpoint-with-a-self-signed-ssl-certificate}

GitLabインスタンスまたはモデルエンドポイントが自己署名証明書で構成されている場合、ルート認証局（CA）証明書をAIゲートウェイの証明書バンドルに追加する必要があります。

これを行うには、次のいずれかの方法があります:

- ルートCA証明書をAIゲートウェイに渡し、認証が成功するようにします。
- ルートCA証明書をAIゲートウェイコンテナのCAバンドルに追加します。

### ルートCA証明書をAIゲートウェイに渡す {#pass-the-root-ca-certificate-to-the-ai-gateway}

ルートCA証明書をAIゲートウェイに渡し、認証が確実に成功するようにするには、`REQUESTS_CA_BUNDLE`と`SSL_CERT_FILE`の環境変数を設定します。GitLabは基本の信頼済みCAリストに[Certifi](https://pypi.org/project/certifi/)を使用するため、次のようにカスタムCAバンドルを設定します:

1. Certifi `cacert.pem`ファイルをダウンロードします:

   ```shell
   curl "https://raw.githubusercontent.com/certifi/python-certifi/2024.07.04/certifi/cacert.pem" --output cacert.pem
   ```

1. 自己署名ルートCA証明書をファイルに追記します。たとえば、証明書を作成するために`mkcert`を使用した場合:

   ```shell
   cat "$(mkcert -CAROOT)/rootCA.pem" >> path/to/your/cacert.pem
   ```

1. `REQUESTS_CA_BUNDLE`と`SSL_CERT_FILE`を`cacert.pem`ファイルのパスに設定します。たとえば、GDKの場合、`$GDK_ROOT/gdk.yml`の`env`セクションに次を追加し、`gdk restart`を実行します:

   ```yaml
   env:
     REQUESTS_CA_BUNDLE: "/path/to/your/cacert.pem"
     SSL_CERT_FILE: "/path/to/your/cacert.pem"
   ```

### ルートCA証明書をAIゲートウェイコンテナのCAバンドルに追加する {#add-the-root-ca-certificate-to-the-ai-gateway-containers-ca-bundle}

AIゲートウェイがカスタムCAによって署名されたGitLab Self-Managedインスタンスの証明書を信頼できるようにするには、ルートCA証明書をAIゲートウェイコンテナのCAバンドルに追加します。手順は、AIゲートウェイをどのようにデプロイしたかによって異なります。

#### GitLab Helmチャートデプロイメントの場合 {#for-a-gitlab-helm-chart-deployment}

前提条件: 

- GitLabチャート10.1以降。

GitLab HelmチャートでAIゲートウェイをデプロイした場合は、チャートの[カスタム認証局](https://docs.gitlab.com/charts/charts/globals/#custom-certificate-authorities)を使用します。このチャートは、ルートCA証明書をAIゲートウェイコンテナのシステムCAバンドルに追加します。AIゲートウェイはデフォルトでCertifiを使用するため、AIゲートウェイをシステムCAバンドルにも向ける必要があります。

ルートCA証明書を追加するには:

1. ルートCA証明書からシークレットを作成します。キー名には`.crt`拡張子を保持してください:

   ```shell
   kubectl create secret generic custom-ca --namespace=<gitlab_namespace> \
     --from-file=custom-ca.crt=<path_to_root_ca_certificate>
   ```

1. `values.yaml`ファイルで、シークレットを`global.certificates.customCAs`に追加します。AIゲートウェイ用の`REQUESTS_CA_BUNDLE`と`SSL_CERT_FILE`をシステムCAバンドルに向けます:

   ```yaml
   global:
     certificates:
       customCAs:
         - secret: custom-ca

   ai-gateway:
     extraEnvironmentVariables:
       - name: REQUESTS_CA_BUNDLE
         value: /etc/ssl/certs/ca-certificates.crt
       - name: SSL_CERT_FILE
         value: /etc/ssl/certs/ca-certificates.crt
   ```

1. GitLab Helmチャートを再デプロイします。

#### スタンドアロンのAIゲートウェイHelmチャートデプロイメントの場合 {#for-a-standalone-ai-gateway-helm-chart-deployment}

AIゲートウェイHelmチャートを単独でデプロイする場合、`global.certificates.customCAs`は効果がありません。代わりに、ルートCA証明書を含むCAバンドルをマウントします:

1. AIゲートウェイのポッドから`/etc/ssl/certs/ca-certificates.crt`バンドルをローカルファイルにコピーします。ポッド名を確認するには、`kubectl get pods --namespace=ai-gateway`を実行します。

   ```shell
   kubectl exec --namespace=ai-gateway <ai_gateway_pod_name> -- cat /etc/ssl/certs/ca-certificates.crt > ca-certificates.crt
   ```

   FIPS検証済みイメージを使用する場合は、代わりに`/etc/pki/tls/certs/ca-bundle.crt`をコピーしてください。

1. ルートCA証明書をローカルファイルに追加します:

   ```shell
   cat <path_to_root_ca_certificate> >> ca-certificates.crt
   ```

1. ローカルファイルからシークレットを作成します:

   ```shell
   kubectl create secret generic ai-gateway-ca-bundle --namespace=ai-gateway \
     --from-file=ca-certificates.crt=ca-certificates.crt
   ```

1. `values.yaml`ファイルで、シークレットをマウントします。`REQUESTS_CA_BUNDLE`と`SSL_CERT_FILE`をマウントされたファイルに向けます:

   ```yaml
   volumes:
     - name: ca-bundle
       secret:
         secretName: ai-gateway-ca-bundle
         optional: false

   volumeMounts:
     - name: ca-bundle
       mountPath: /etc/ai-gateway/certs
       readOnly: true

   extraEnvironmentVariables:
     - name: REQUESTS_CA_BUNDLE
       value: /etc/ai-gateway/certs/ca-certificates.crt
     - name: SSL_CERT_FILE
       value: /etc/ai-gateway/certs/ca-certificates.crt
   ```

1. チャートを再デプロイします。たとえば、`helm upgrade --install`コマンドに`--values values.yaml`を追加します。オフラインの例のように、`--set`で`extraEnvironmentVariables`も設定した場合は、それらのエントリを`values.yaml`内の`extraEnvironmentVariables`リストに移動してください。`--set`はインデックスによってリストエントリを上書きするため、`REQUESTS_CA_BUNDLE`と`SSL_CERT_FILE`が削除されてしまいます。

ローカルバンドルは、それ以降のAIゲートウェイイメージからのCA更新を受け取りません。AIゲートウェイイメージをアップグレードしたら、これらの手順を繰り返してください。

#### Dockerデプロイの場合 {#for-a-docker-deployment}

DockerデプロイメントにルートCA証明書を追加するには:

1. AIゲートウェイイメージからCAバンドルをローカルファイルにコピーします:

   ```shell
   docker run --rm <ai_gateway_image> cat /etc/ssl/certs/ca-certificates.crt > ca-certificates.crt
   ```

   `<ai_gateway_image>`を、実行するAIゲートウェイのイメージとタグに置き換えます。FIPS検証済みイメージを使用する場合は、代わりに`/etc/pki/tls/certs/ca-bundle.crt`をコピーしてください。

1. ルートCA証明書をローカルファイルに追加します:

   ```shell
   cat <path_to_root_ca_certificate> >> ca-certificates.crt
   ```

1. AIゲートウェイコンテナを起動する`docker run`コマンドに、次のオプションを追加します:

   ```shell
   --volume <path_to_ca_bundle>:/etc/ai-gateway/certs/ca-certificates.crt:ro \
   -e REQUESTS_CA_BUNDLE=/etc/ai-gateway/certs/ca-certificates.crt \
   -e SSL_CERT_FILE=/etc/ai-gateway/certs/ca-certificates.crt
   ```

   `<path_to_ca_bundle>`を、ローカルの`ca-certificates.crt`ファイルへの絶対パスに置き換えます。

ローカルバンドルは、それ以降のAIゲートウェイイメージからのCA更新を受け取りません。AIゲートウェイイメージをアップグレードしたら、これらの手順を繰り返してください。

## 相互TLS（mTLS）を必要とするモデルエンドポイントに接続する {#connect-to-a-model-endpoint-that-requires-mutual-tls-mtls}

{{< history >}}

- GitLab 19.2で[導入](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/merge_requests/6084)されました。

{{< /history >}}

モデルエンドポイントまたはその前にあるプロキシが、呼び出し元にクライアント証明書での認証を要求する場合、AIゲートウェイが証明書を提示するように構成します。このアプローチは、`curl --cert`オプションと同等です。

mTLSを必要とするモデルエンドポイントに接続するには、AIゲートウェイで次の環境変数を設定します:

| 変数                  | 必須 | 説明 |
|---------------------------|----------|-------------|
| `AIGW_MTLS__ENABLED`      | はい      | アップストリームモデルエンドポイントにクライアント証明書を提示するには、`true`に設定します。 |
| `AIGW_MTLS__CERT_FILE`    | はい      | クライアント証明書PEMファイルへのパス。結合された証明書と秘密キーを含めることができます。または、別のキーには`AIGW_MTLS__KEY_FILE`を使用します。 |
| `AIGW_MTLS__KEY_FILE`     | いいえ       | `AIGW_MTLS__CERT_FILE`にバンドルされていない場合のクライアント秘密キーへのパス。 |
| `AIGW_MTLS__KEY_PASSWORD` | いいえ       | 暗号化された秘密キーのパスワード。`AIGW_MTLS__KEY_FILE`が必要です。 |
| `AIGW_MTLS__VERIFY`       | いいえ       | アップストリームサーバー証明書の検証を無効にするには、`false`に設定します。`true`がデフォルトです。 |
| `AIGW_MTLS__CA_BUNDLE`    | いいえ       | アップストリームサーバー証明書を検証するために使用されるCAバンドルへのパス（例: 企業CA）。この変数が設定されていない場合、AIゲートウェイは`SSL_CERT_FILE`（設定されている場合）または組み込みのCAバンドルに対して検証します。 |

GitLab Helmチャートデプロイの場合、クライアント証明書をマウントし、変数を設定します:

```yaml
ai-gateway:
  volumes:
    - name: mtls-client-cert
      secret:
        secretName: aigw-mtls-client-cert
        optional: false

  volumeMounts:
    - name: mtls-client-cert
      mountPath: /certs
      readOnly: true

  extraEnvironmentVariables:
    - name: AIGW_MTLS__ENABLED
      value: "true"
    - name: AIGW_MTLS__CERT_FILE
      value: /certs/client.pem
```

Dockerデプロイの場合、同じ環境変数を使用し、`--volume /path/to/client.pem:/certs/client.pem`で証明書をマウントします。

AIゲートウェイは、アップストリームサーバーがTLSハンドシェイク中に証明書をリクエストした場合にのみ、クライアント証明書を提示します。この設定は、クライアント証明書を必要としないモデルエンドポイントには影響しません。

## AIゲートウェイDockerイメージをアップグレードする {#upgrade-the-ai-gateway-docker-image}

AIゲートウェイをアップグレードするには、GitLabのバージョンに一致するタグが付いたDockerイメージをプルします。タグの選択方法については、[標準イメージ](#standard-images)を参照してください。AIゲートウェイがGitLabのバージョンよりも新しい場合、フローが失敗することがあります。詳細については、[フローの開始時に発生するエラー: `Forbidden by auth provider`](ai_gateway_troubleshooting.md#error-forbidden-by-auth-provider-when-a-flow-starts)を参照してください。

1. 実行中のコンテナを停止します。

   ```shell
   sudo docker stop gitlab-aigw
   ```

1. 既存のコンテナを削除します。

   ```shell
   sudo docker rm gitlab-aigw
   ```

1. 新しいイメージをプルして[実行](#start-a-container-from-the-image)します。
1. 環境変数がすべて正しく設定されていることを確認します。

## セキュリティアップデートとイメージ検証 {#security-updates-and-image-verification}

最新のセキュリティパッチを実行していることを確認するには、デプロイ方法に基づいてこれらのガイドラインに従ってください。

### KubernetesまたはHelmデプロイメントの場合 {#for-kubernetes-or-helm-deployments}

0.7.0より前の[チャートバージョン](https://gitlab.com/gitlab-org/charts/ai-gateway-helm-chart/-/packages)とKubernetesは、デフォルトで`imagePullPolicy: IfNotPresent`を使用するため、タグが変更されていない場合は更新されたイメージをプルしません。これは、同じバージョンタグでリリースされたセキュリティパッチを見逃す可能性があることを意味します。

イメージダイジェストを使用する次のアプローチを使用する必要があります:

```shell
# Find the image digest from the container registry
# Use this digest in your Helm install/upgrade command

helm upgrade --install ai-gateway \
  ai-gateway/ai-gateway \
  --set="image.tag=self-hosted-v18.2.1-ee@sha256:abc123..." \
  # ... other flags
```

または、次のいずれかのアプローチで`imagePullPolicy`を使用できます:

- `imagePullPolicy`を`Always`に設定します:

  ```shell
  helm upgrade --install ai-gateway \
    ai-gateway/ai-gateway \
    --set="image.pullPolicy=Always" \
    # ... other flags
  ```

- `pullPolicy`を`values.yaml`に追加します:

  ```yaml
  image:
    pullPolicy: Always
  ```

更新のプルを強制するには:

```shell
kubectl rollout restart deployment/ai-gateway -n ai-gateway
```

### Dockerデプロイメントの場合 {#for-docker-deployments}

アップグレード時に、最新イメージをプルしていることを検証します:

```shell
# Check current image digest
docker images --digests | grep ai-assist

# Pull latest version explicitly
docker pull registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway:<ai-gateway-tag>

# Verify digest changed
docker images --digests | grep ai-assist
```

イミュータブルなデプロイメントにイメージダイジェストを使用するには:

```shell
docker run -d -p 5052:5052 -p 50052:50052 \
 -e AIGW_GITLAB_URL=<your_gitlab_instance> \
 -e AIGW_GITLAB_API_URL=https://<your_gitlab_domain>/api/v4/ \
 -e DUO_WORKFLOW_SELF_SIGNED_JWT__SIGNING_KEY="$(cat duo_workflow_jwt.key)" \
 -e DUO_WORKFLOW_SELF_SIGNED_JWT__VALIDATION_KEY="$(cat duo_workflow_validation.key)" \
 -e AIGW_SELF_SIGNED_JWT__SIGNING_KEY="$(cat aigw_signing.key)" \
 -e AIGW_SELF_SIGNED_JWT__VALIDATION_KEY="$(cat aigw_validation.key)" \
 registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway:self-hosted-v18.2.1-ee@sha256:abc123...
```

## 代替インストール方法 {#alternative-installation-methods}

AIゲートウェイをインストールする代替方法については、[イシュー463773](https://gitlab.com/gitlab-org/gitlab/-/issues/463773)を参照してください。

## ヘルスチェックとデバッグ {#health-check-and-debugging}

GitLab Duo Self-Hostedインストールのデバッグを行うには、次のコマンドを実行します:

```shell
sudo gitlab-rake gitlab:duo:verify_self_hosted_setup
```

以下を確認してください:

- AIゲートウェイのURLが正しく設定されている（`ApplicationSetting.current.ai_gateway_url`を通じて）。
- GitLab Duoアクセスは、`/admin/code_suggestions`経由でルートユーザーに対して明示的に有効にされています。

アクセスの問題が解決しない場合は、認証が正しく構成されており、ヘルスチェックが通過していることを確認します。

永続的な問題がある場合、エラーメッセージは`AIGW_AUTH__BYPASS_EXTERNAL=true`で認証をバイパスすることを提案する可能性がありますが、これはトラブルシューティングの場合のみ行ってください。

**管理者** > **GitLab Duo**に移動して、[ヘルスチェック](../administration/gitlab_duo/configure/_index.md#run-a-health-check-for-gitlab-duo)を実行することもできます。

これらのテストはオフライン環境で実行されます:

| テスト | 説明 |
|-----------------|-------------|
| ネットワーク | テスト対象:<br>\- AIゲートウェイのURLが、`application_settings`テーブルを通じてデータベースに正しく設定されている。<br> \- お使いのインスタンスが構成されたURLに接続できるかどうか。<br><br>インスタンスがURLに接続できない場合、ファイアウォールまたはプロキシサーバーの設定が[接続を許可](../administration/gitlab_duo/configure/_index.md)していることを確認してください。環境変数`AI_GATEWAY_URL`はレガシー互換性のためにまだサポートされていますが、管理性を向上させるためにはデータベースを介してURLを構成することをお勧めします。 |
| ライセンス | ライセンスにコード提案機能へアクセスする機能があるかどうかをテストします。 |
| システム連携 | インスタンスでコード提案を使用できるかどうかをテストします。システム連携アセスメントが失敗した場合、ユーザーはGitLab Duo機能を使用できない可能性があります。 |

## AIゲートウェイを監視する {#monitor-the-ai-gateway}

Prometheusを使用して、AIゲートウェイの使用状況とパフォーマンスに関するメトリクスを収集します。

### AIゲートウェイのPrometheusメトリクスを設定する {#set-up-prometheus-metrics-for-the-ai-gateway}

Prometheusメトリクスを設定するには:

1. 必要な環境変数を設定し、ポート`8082`を開きます:

   ```shell
   -e AIGW_FASTAPI__METRICS_HOST=0.0.0.0
   -e AIGW_FASTAPI__METRICS_PORT=8082
   ```

### GitLab Duo Workflowサービス用にPrometheusを設定する {#set-up-prometheus-for-the-gitlab-duo-workflow-service}

GitLab Duo WorkflowサービスでPrometheusメトリクスを設定するには:

1. 必要な環境変数を設定し、ポート`8083`を開きます:

   ```shell
   -e PROMETHEUS_METRICS__ADDR=0.0.0.0
   -e PROMETHEUS_METRICS__PORT=8083
   ```

1. `gitlab-ai-gateway`コンテナからホストにメトリクスポートを公開します:

   - Docker CLIの場合:

     ```shell
     -p 8082:8082 \
     -p 8083:8083 \
     ```

   - Docker Composeの場合、`gitlab-ai-gateway`サービスに追加します:

     ```shell
     ports:
       - "8082:8082"
       - "8083:8083"
     ```

   これにより、AIゲートウェイメトリクスエンドポイントがポート`8082`に、GitLab Duo Workflow Serviceメトリクスエンドポイントがポート`8083`に公開されます。

1. AIゲートウェイコンテナを再起動します。

### Prometheusをメトリクスのスクレイプに構成する {#configure-prometheus-to-scrape-metrics}

AIゲートウェイとGitLab Duo Workflowサービスからメトリクスを収集するには、次の`prometheus.yml`設定をPrometheusインスタンスに追加します。この設定では、Prometheusは15秒ごとに両方のサービスからメトリクスをスクレイプします。

```yaml
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'ai-gateway'
    static_configs:
      - targets: ['<your_AIGW_domain>:8082']
    scheme: 'http'
    metrics_path: '/metrics'

  - job_name: 'duo-agent-platform-service'
    static_configs:
      - targets: ['<your_duo_agent_platform_service_domain>:8083']
    scheme: 'http'
    metrics_path: '/metrics'
```

### メトリクス収集を検証する {#verify-metrics-collection}

AIゲートウェイとGitLab Duo Workflowサービスのターゲットが収集されていることを検証するには:

1. Prometheus UIで、**Status > Targets**に移動します。
1. **Alerts**または**Graph**タブに移動してメトリクスをクエリします。AIゲートウェイとGitLab Duo Workflowサービスは、次のエンドポイントでメトリクスを公開します:

   - AIゲートウェイ: `http://<your_AIGW_domain>:8082/metrics`
   - GitLab Duo Workflowサービス: `http://<your_duo_agent_platform_service_domain>:8083/metrics`

## AIゲートウェイはオートスケールする必要がありますか？ {#does-the-ai-gateway-need-to-autoscale}

オートスケールは必須ではありませんが、変動するワークロード、高い並行処理要件、または予測不能な使用パターンを持つ環境には推奨されます。GitLab本番環境では:

- ベースライン設定: 2 CPUコアと8 GB RAMを備えた単一のAIゲートウェイインスタンスは、約40の並行処理リクエストを処理できます。
- スケーリングガイドライン: AWS t3.2xlargeインスタンス（8 vCPU、32 GB RAM）のような大規模な設定では、ゲートウェイはベースライン設定の4倍に相当する最大160の並行処理リクエストを処理できます。
- リクエストスループット: GitLab.comの観測された使用状況から、1000アクティブユーザーあたり7 RPS（1秒あたりのリクエスト数）が計画にとって合理的なメトリクスであることが示唆されています。
- オートスケールオプション: Kubernetes Horizontal Pod Autoscalers（HPA）または類似のメカニズムを使用して、CPU、メモリ使用率、または要求レイテンシーのしきい値などのメトリクスに基づいてインスタンスの数を動的に調整します。

## デプロイサイズ別の設定例 {#configuration-examples-by-deployment-size}

- 小規模デプロイ:
  - 2 vCPUと8 GB RAMを備えた単一のインスタンス。
  - 最大40の並行処理リクエストを処理します。
  - 最大50ユーザーで予測可能なワークロードを持つチームまたは組織。
  - 固定インスタンスで十分な場合があります。オートスケールはコスト効率性のために無効にできます。
- 中規模デプロイ:
  - 8 vCPUと32 GB RAMを備えた単一のAWS t3.2xlargeインスタンス。
  - 最大160の並行処理リクエストを処理します。
  - 50～200ユーザーで中程度の並行処理要件を持つ組織。
  - 50% CPU使用率または500msを超える要求レイテンシーのしきい値を持つKubernetes HPAを実装します。
- 大規模デプロイ:
  - 複数のAWS t3.2xlargeインスタンスまたは同等のもののクラスター。
  - 各インスタンスは160の並行処理リクエストを処理し、複数のインスタンスで数千人のユーザーにスケールします。
  - 200人以上のユーザーを抱え、変動する高並行処理ワークロードを持つ企業。
  - HPAを使用して、リアルタイムの需要に基づいてポッドをスケールし、クラスター全体のリソース調整のためにノードオートスケールと組み合わせます。

## AIゲートウェイコンテナの仕様とリソース割り当て {#ai-gateway-container-specs-and-resource-allocation}

AIゲートウェイは、次のリソース割り当てで効果的に動作します:

- コンテナあたり2 CPUコアと8 GBのRAM。
- コンテナは、通常、GitLab本番環境で約7.39%のCPUとそれに比例したメモリを利用し、成長やバーストアクティビティに対応する余地を残しています。

## リソース競合の軽減戦略 {#mitigation-strategies-for-resource-contention}

- Kubernetesのリクエストと制限を使用して、AIゲートウェイコンテナが保証されたCPUとメモリ割り当てを受け取ることを確認します。例: 

  ```yaml
  resources:
    requests:
      memory: "16Gi"
      cpu: "4"
    limits:
      memory: "32Gi"
      cpu: "8"
  ```

- PrometheusやGrafanaのようなツールを実装して、リソース使用率（CPU、メモリ、レイテンシー）を追跡し、ボトルネックを早期に検出します。
- ノードまたはインスタンスをAIゲートウェイに排他的に割り当てて、他のサービスとのリソース競合を防ぎます。

## スケーリング戦略 {#scaling-strategies}

- Kubernetes HPAを使用して、次のようなリアルタイムのメトリクスに基づいてポッドをスケールします:
  - 平均CPU使用率が50%を超える。
  - 要求レイテンシーが常に500msを超える。
  - ノードオートスケールを有効にして、ポッドの増加に合わせてインフラストラクチャリソースを動的にスケールします。

## スケーリングの推奨事項 {#scaling-recommendations}

| デプロイサイズ | インスタンスタイプ      | リソース             | 容量（並行処理リクエスト） | スケーリングの推奨事項                     |
|------------------|--------------------|------------------------|---------------------------------|---------------------------------------------|
| 小            | 2 vCPU、8 GB RAM | 単一インスタンス        | 40                              | 固定デプロイメント。オートスケールなし。           |
| 中           | AWS t3.2xlarge    | 単一インスタンス     | 160                             | CPUまたはレイテンシーのしきい値に基づくHPA。     |
| 大            | 複数のt3.2xlarge | クラスター化されたインスタンス   | インスタンスあたり160               | 高需要のためのHPA + ノードオートスケール。     |

## 複数のGitLabインスタンスをサポートする {#support-multiple-gitlab-instances}

単一のAIゲートウェイをデプロイして複数のGitLabインスタンスをサポートするか、インスタンスまたは地理的リージョンごとに個別のAIゲートウェイをデプロイできます。どちらが適切かを判断するために、以下を考慮してください:

- 1,000請求対象ユーザーあたり毎秒約7リクエストの予想トラフィック。
- すべてのインスタンスにおける合計並行処理リクエスト数に基づくリソース要件。
- 各GitLabインスタンスのベストプラクティス認証設定。

## AIゲートウェイとインスタンスを併置する {#co-locate-your-ai-gateway-and-instance}

AIゲートウェイは、場所に関係なくユーザーに最適なパフォーマンスを保証するために、世界中の複数のリージョンで利用可能です:

- GitLab Duo機能の応答時間の改善。
- 地理的に分散したユーザーのレイテンシーを削減。
- データ主権要件へのコンプライアンス。

AIゲートウェイは、GitLabインスタンスと同じ地理的リージョンに配置し、特にレイテンシーに敏感なコード提案のような機能のために、スムーズなデベロッパーエクスペリエンスを提供する必要があります。
