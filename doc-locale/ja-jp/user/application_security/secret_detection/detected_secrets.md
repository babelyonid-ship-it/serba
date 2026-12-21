---
stage: Security Factory
group: Secret Detection
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: 検出されたシークレット
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

## シークレットカテゴリ {#secret-categories}

GitLab Secret Detectionは、ルールベース検出とジェネリック検出の2つのアプローチを使用してシークレットを識別します。

### ルールベース検出 {#rule-based-detection}

ルールベース検出は、スキャンされたコンテンツを各認証情報タイプの既知のパターン（ルールと呼ばれます）と照合することで、シークレットを識別します。たとえば、GitLabのパーソナルアクセストークンは、`glpat-`の後に20文字の文字列が続くパターンで識別されます。GitLabは、デフォルトで主要なベンダーをカバーする[200以上のルール](#supported-rules-for-rule-based-detection)をサポートしています。

ルールベース検出のカバー範囲は、アナライザーがサポートするルールに限定されます。サポートされているルールに一致しないシークレットは検出されません。Gitleaksベースのアナライザーと[GitLab Secret Scanning](gitlab_secret_scanner/_index.md)の両方が、ルールベース検出をサポートしています。

### ジェネリック検出 {#generic-detection}

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: ベータ版

{{< /details >}}

ルールベース検出では、すでに認識しているパターンに一致するシークレットのみを検出できます。多くの認証情報は、公開された形式や一貫した形式に従っていないため、どのルールにも一致しません。たとえば、内部サービスのパスワード、データベース接続文字列、識別可能なプレフィックスのないAPIキーなどです。ジェネリック検出は、これらのシークレットを対象としています。固定パターンと照合する代わりに、ジェネリック検出は値の周囲のコンテキストと値自体のプロパティを調べます。両方のシグナルによって、その値が認証情報である可能性が判断されます。

ジェネリック検出は既知のパターンに依存しないため、ルールベース検出では見逃されるシークレットも検出できます。また、誤検知が発生しやすいため、GitLab Secret Scanningにはノイズを減らすための誤検知削減機能が含まれています。

GitLab Secret Scanningは、ジェネリック検出をサポートする唯一のGitLabアナライザーです。詳細については、[ジェネリックシークレット](gitlab_secret_scanner/_index.md#generic-secrets)を参照してください。

ジェネリック検出は、明らかな`secret = "value"`代入に限定されません。次のスニペットは、ジェネリック検出が識別する、より分かりにくい値の例と、それぞれが生成する検出結果を示しています:

```plaintext
# Secret assigned in a Perl hash, not a plain key-value pair
$config{'webhook_token'} = "Of0Pg2Qh4Ri6Sj8Tk";

# Password stored as the content of an XML element, not an attribute
<db_password>Ct8Du0Ev2Fw4Gx6Hy</db_password>

# API key passed as a URL query parameter
https://app.gitlab.com?api_key=Of3Pg5Qh7Ri9Sj1Tk

# Token embedded as a literal value in a SQL statement
INSERT INTO secrets (key, value) VALUES ('api_token', 'Kb1Lc3Md5Ne7Of9Pg');

# Password assigned through an environment variable lookup, not a plain variable
ENV["redis_pass"] = "Tt7Yy9Uu1Ii3OoPp5"

# Token passed as an argument to a setter method, not a direct assignment
config.put("dbToken", "Kb8Lc0Md2Ne4Of6Pg");

# Bearer token embedded in an XML configuration property
<property name="authorizationHeader" value="Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"/>

# Secret passed as a CLI flag, not a variable assignment
curl "https://api.example.com/v1/deploy" --api-token=7bN2vLpQ9wXzKfM4

# Credential left behind in a comment
# old admin password was T3mpP@ssw0rd2023XyZ1, rotate before removing this line

# UUID-formatted secret
client_secret: 123e4567-e89b-12d3-a456-426614174000

# Secret disguised by Base64 encoding
auth_token = "c2VjcmV0LWFwaS1rZXktdmFsdWU="

# Secret disguised by hex encoding
signing_key = "4f3c2b1a9e8d7c6b5a4938271605f4e3d2c1b0a"
```

#### ジェネリックシークレットの検出結果 {#generic-secret-findings}

ジェネリックシークレットが見つかると、GitLabは検出した値の種類に基づいて、脆弱性レポート内の検出結果にラベルを付けます:

- `Generic Password`: データベースのパスワードやサービスのパスワードなど、人間が定義したパスワード。
- `Generic Secret`: 既知のベンダー形式と一致しない、APIキーやアクセストークンなどの機械生成の認証情報。
- `Generic UUID Secret`、`Generic Base64-Encoded Secret`、`Generic Base64URL-Encoded Secret`、`Generic Hex-Encoded Secret`、`Generic JWT Token`、`Generic Paseto Token`: GitLabが形式によってさらに分類した、機械生成の認証情報。

各検出結果には、その値がフラグ付けされた理由を説明する説明文が含まれています。説明文には、値が実際のシークレットであるかどうかを確認する方法、確認済みのシークレットをローテーションする方法、誤検知を却下する方法に関するガイダンスが記載されています。

#### ジェネリック検出で見逃される可能性があるシークレット {#secrets-generic-detection-might-miss}

ジェネリック検出は、値が何を行うかを確認するのではなく、キーワードや値の形式などの周辺情報からシークレットを識別します。このアプローチにはトレードオフがあります。誤検知削減機能を使用していても、シークレットではない値が検出結果として表示されることがあります。例: 

- `full_key = prefix + secret_suffix`のような、連結や文字列補間によって作成されたシークレット。
- `key`、`secret`、`token`、`password`などのラベルが付いていない、ハードコードされた値のような、近くに認識可能なキーワードがないシークレット。
- ベンダー提供の依存関係、生成されたファイル、ドキュメントなど、ジェネリック検出が除外するファイルまたはパス内のシークレット。
- そのシークレットのタイプについてジェネリック検出が想定する最小の長さより短い値。
- 中程度または低い信頼度で報告されたシークレット。デフォルトでは、GitLab Secret Scanningは脆弱性レポートに高い信頼度の検出結果のみを表示します。これを変更するには、[信頼度レベル](gitlab_secret_scanner/_index.md#confidence-level)を参照してください。

## ルールベース検出でサポートされているルール {#supported-rules-for-rule-based-detection}

この表は、ルールベース検出で使用されるルールを示しています。Gitleaksベースのアナライザーとルールセットは、GitLab Secret Scanningと同じルールセットを使用しますが、有効性チェックは一方のアナライザーの検出結果に対してのみ実行される場合があります。

各ルールについて、この表には次の内容が示されています:

- パイプラインシークレット検出、クライアント側のシークレット検出、シークレットプッシュ保護: そのタイプのシークレット検出がルールをサポートしているかどうか。
- 有効性チェック: ルールによって検出されたシークレットがアクティブかどうかをGitLabが確認できるかどうか。
- 有効性チェックアナライザー: GitLabが有効性を確認する対象となる、どちらのアナライザーの検出結果か:
  - `Both`: 両方のアナライザーからの検出結果。
  - `GitLab Secret Scanning`: GitLab Secret Scanningのみからの検出結果。
  - `None`: このルールには有効性チェックがありません。

詳細については、[有効性チェック](../vulnerabilities/validity_check.md)を参照してください。

シークレット検出ルールは、[デフォルトのルールセット](https://gitlab.com/gitlab-org/security-products/secret-detection/secret-detection-rules/-/tree/main)で更新されます。削除または更新されたパターンを持つ検出されたシークレットは、トリアージできるように、開いたままになります。

新しいシークレット検出ルールを追加する場合は、すべてのGitLabユーザーに対して[新しい検出ルールを提案](pipeline/configure.md#propose-new-detection-rules)するか、特定のプロジェクトに対して[ルールセットをカスタマイズ](pipeline/configure.md#customize-analyzer-rulesets)します。

<!--
  The "Validity check" and "Validity check analyzer" columns are generated.
  Do not edit them by hand. To update them, run:
    bundle exec rake gitlab:secret_detection:validity_docs:compile
  Add new rule rows by hand. The task fills in the last two columns of each row.
-->
<!-- vale gitlab_docs.Capitalization = NO -->
<!-- vale gitlab_base.Spelling = NO -->
<!-- vale gitlab_base.SentenceSpacing = NO -->

| 説明                                   | ID                                            | パイプラインシークレット検出 | クライアントサイドシークレット検出 | シークレットプッシュ保護 | 有効性チェック | 有効性チェックアナライザー                |
|:----------------------------------------------|:----------------------------------------------|:--------------------------|:-----------------------------|:-----------------------|:---------------|:---------------------------------------|
| Adafruit IOキー                                   | AdafruitIOKey                                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| AdobeクライアントID (OAuth Web)                       | Adobe Client ID (Oauth Web)                   | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Adobeクライアントのシークレット                               | Adobe Client Secret                           | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Adobe IMS Access Token                            | AdobeIMSAccessToken                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Age secret key                                    | Age secret key                                | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Aivenサービスパスワード                            | AivenServicePassword                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Alibaba AccessKey ID                              | Alibaba AccessKey ID                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Alibaba Secret Key                                | Alibaba Secret Key                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Amazon OAuthクライアントID                            | AmazonOAuthClientID                           | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Anthropic APIキー                                 | anthropic_key                                 | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Artifactory APIキー                               | ArtifactoryApiKey                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Artifactory IDトークン                        | ArtifactoryIdentityToken                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| AsanaクライアントID                                   | Asana Client ID                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Asanaクライアントのシークレット                               | Asana Client Secret                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| AsanaパーソナルアクセストークンV1                    | AsanaPersonalAccessTokenV1                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| AsanaパーソナルアクセストークンV2                    | AsanaPersonalAccessTokenV2                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Atlassian admin API key / Bitbucket repository access token | AtlassianApiKey                               | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Atlassian API token                               | Atlassian API token                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Atlassian user API token                          | AtlassianUserApiToken                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Auth0 Application Client Secret                   | Auth0ApplicationClientSecret                  | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| AWSアクセスキーID                                 | AWS                                           | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| AWS Secret Access Key                             | AWSSecretAccessKey                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| AWSセッショントークン                                 | AWSSessionToken                               | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| AWS Cognito IdentityプールID                      | AWSCognitoIdentityPoolID                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| AWS Bedrockキー                                   | AWSBedrockKey                                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| AWS Bedrock Short Lived Key                       | AWSBedrockShortLivedKey                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure API管理ゲートウェイキー                  | AzureAPIManagementGatewayKey                  | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure API管理ダイレクトキー                   | AzureAPIManagementDirectKey                   | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure App Config Connection String                | AzureAppConfigConnectionString                | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure Communication Services Connection String    | AzureCommServicesConnectionString             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure Cosmos DB認証情報                       | AzureCosmosDBCredentials                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure Entraクライアントシークレット                         | AzureEntraClientSecret                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure Entra ID Token                              | AzureEntraIDToken                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure EventGridアクセスキー                        | AzureEventGridAccessKey                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure EventGrid Access via Shared Access Signature | AzureEventGridSAS                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure Functions API Key (header)                  | AzureFunctionsAPIKeyViaHeader                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure Functions API Key (URL)                     | AzureFunctionsAPIKeyViaURL                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure Logic App Shared Access Signature           | AzureLogicAppSAS                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Azure OpenAI API key                              | AzureOpenAIAPIKey                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azureパーソナルアクセストークン                       | AzurePersonalAccessToken                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Azure SignalRアクセスキー                          | AzureSignalRAccessKey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Beamer API token                                  | Beamer API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Bitbucket client ID                               | Bitbucket client ID                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Bitbucket client secret                           | Bitbucket client secret                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Brevo APIトークン                                   | Sendinblue API token                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Brevo SMTPトークン                                  | Sendinblue SMTP token                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Canada Digital Service Notify APIキー             | CDSCanadaNotifyAPIKey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| CircleCIアクセストークン                             | CircleCI access tokens                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Clojarsデプロイトークン                              | Clojars API token                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Contentful delivery API token                     | Contentful delivery API token                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Contentfulパーソナルアクセストークン                  | ContentfulPersonalAccessToken                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Contentful preview API token                      | Contentful preview API token                  | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Databricks API token                              | Databricks API token                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| DataDog APIキー                                   | DataDogAPIKey                                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| DigitalOcean OAuthアクセストークン                   | digitalocean-access-token                     | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| DigitalOceanパーソナルアクセストークン                | digitalocean-pat                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| DigitalOcean更新トークン                        | digitalocean-refresh-token                    | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Discord API key                                   | Discord API key                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Discord client ID                                 | Discord client ID                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Discord client secret                             | Discord client secret                         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Dockerパーソナルアクセストークン                      | DockerPersonalAccessToken                     | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Doppler API token                                 | Doppler API token                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Doppler Service token                             | Doppler Service token                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Dropbox API secret/key                            | Dropbox API secret/key                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Dropbox application access token                  | DropboxAppAccessToken                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Dropbox long lived API token                      | Dropbox long lived API token                  | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Dropbox short lived API token                     | Dropbox short lived API token                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Duffel API token                                  | Duffel API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Dynatrace platform token / OAuth client secret    | DynatracePlatformToken                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| EasyPost本番環境APIキー                       | EasyPost API token                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| EasyPost test APIキー                             | EasyPost test API token                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Facebook token                                    | Facebook token                                | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Fastly APIユーザーまたは認証トークン               | Fastly API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Figmaパーソナルアクセストークン                       | FigmaPersonalAccessToken                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Finicity API token                                | Finicity API token                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Finicity client secret                            | Finicity client secret                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Flutterwave production encrypted key              | FlutterwaveProdEncryptedKey                   | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Flutterwave test暗号化されたキー                    | Flutterwave encrypted key                     | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Flutterwave production public key                 | FlutterwaveProdPublicKey                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Flutterwave test公開キー                       | Flutterwave public key                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Flutterwave production secret key                 | FlutterwaveProdSecretKey                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Flutterwave testシークレットキー                       | Flutterwave secret key                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Frame.io API token                                | Frame.io API token                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| GCP API key or Google API key                     | GCP API key                                   | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | Both |
| GCP OAuthクライアントのシークレット                           | GCP OAuth client secret                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Google (GCP) サービスアカウント                      | Google (GCP) Service-account                  | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GCP Vertex Express Mode Key                       | GCPVertexExpressModeKey                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitHub appトークン                                  | Github App Token                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitHub App Installationトークン                     | GithubAppInstallationToken                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| GitHub fine-grained personal access token         | GithubFineGrainedPersonalAccessToken          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| GitHub OAuthアクセストークン                         | Github OAuth Access Token                     | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| GitHubパーソナルアクセストークン (クラシック)            | Github Personal Access Token                  | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| GitHub更新トークン                              | Github Refresh Token                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab CI/CDジョブトークン                            | gitlab_ci_build_token                         | {{< yes >}} | {{< yes >}} | {{< no >}} | {{< yes >}} | Both |
| GitLab CI/CD job token (JWT)                      | gitlab_ci_build_token_jwt                     | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLabデプロイトークン                               | gitlab_deploy_token                           | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab deploy token (routable)                    | gitlab_deploy_token_routable                  | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab deploy token in a Git URL                  | gitlab_deploy_token_in_url                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab feature flags client token                 | gitlab_feature_flags_client_token             | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLabフィードトークン                                 | gitlab_feed_token                             | {{< yes >}} | {{< yes >}} | {{< no >}} | {{< no >}} | None |
| GitLabフィードトークンv2                              | gitlab_feed_token_v2                          | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab IAM OAuth access token                     | gitlab_iam_access_token                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab IAM OAuth authorization code               | gitlab_iam_authorization_code                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab IAM OAuth refresh token                    | gitlab_iam_refresh_token                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab受信メールトークン                       | gitlab_incoming_email_token                   | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab Kubernetesエージェントトークン                     | gitlab_kubernetes_agent_token                 | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab Kubernetes agent token (routable)          | gitlab_kubernetes_agent_token_routable        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab OAuthアプリケーションのシークレット                   | gitlab_oauth_app_secret                       | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab path-dependent feed token                  | gitlab_feed_token_path_dependent              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLabパーソナルアクセストークン                      | gitlab_personal_access_token                  | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab personal access token (routable)           | gitlab_personal_access_token_routable         | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab personal access token (routable, versioned) | gitlab_personal_access_token_routable_versioned | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLabパイプライントリガートークン                     | gitlab_pipeline_trigger_token                 | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab pipeline trigger token in a trigger URL    | gitlab_pipeline_trigger_token_in_url          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab Runner認証トークン                | gitlab_runner_auth_token                      | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab runner authentication token (routable)     | gitlab_runner_auth_token_routable             | {{< yes >}} | {{< yes >}} | {{< yes >}} | {{< yes >}} | Both |
| GitLab runner controller token                    | gitlab_runner_controller_token                | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab Runner登録トークン                  | gitlab_runner_registration_token              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab SCIM OAuthトークン                           | gitlab_scim_oauth_token                       | {{< yes >}} | {{< yes >}} | {{< no >}} | {{< yes >}} | Both |
| GitLab session cookie                             | gitlab_session_cookie                         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| GitLab stateless access token                     | gitlab_stateless_access_token                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| GitLab workspace token                            | gitlab_workspace_token                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| GoCardless API token                              | GoCardless API token                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Grafana service account token                     | GrafanaServiceAccountToken                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Grafana cloud access policy token                 | GrafanaCloudAccessPolicyToken                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| HashiCorp Terraform APIトークン                     | Hashicorp Terraform user/org API token        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| HashiCorp Vault batchトークン                       | Hashicorp Vault batch token                   | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| HashiCorp Vault Serviceトークン                     | HashicorpVaultServiceToken                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Heroku APIキーまたはアプリケーション認可トークン | Heroku API Key                                | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Highnote Liveシークレットキー                          | HighnoteLiveSecretKey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Highnote Testシークレットキー                          | HighnoteTestSecretKey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| HubSpot private app APIトークン                     | Hubspot API token                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Hugging Face Userアクセストークン                    | HuggingFaceUserAccessToken                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Instagram access token                            | Instagram access token                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Intercom API Token                                | Intercom API token                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| IntercomクライアントのシークレットまたはクライアントID               | Intercom client secret/ID                     | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Ionicパーソナルアクセストークン                       | Ionic API token                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| JFrog Platform Access Tokens                      | JfrogPlatformAccessToken                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Kubernetes Service Accountトークン                  | KubernetesServiceAccToken                     | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| LangChain APIキー                                 | LangChainAPIKey                               | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Linear API token                                  | Linear API token                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| LinearクライアントのシークレットまたはID (OAuth 2.0)            | Linear client secret/ID                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| LinkedInクライアントID                                | Linkedin Client ID                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| LinkedInクライアントのシークレット                            | Linkedin Client secret                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Lob APIキー                                       | Lob API Key                                   | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Lob公開APIキー                           | Lob Publishable API Key                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Mailchimp API key                                 | Mailchimp API key                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Mailgun private API token                         | Mailgun private API token                     | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Mailgunパブリック検証キー                   | Mailgun public validation key                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Mailgun webhook signing key                       | Mailgun webhook signing key                   | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Mapbox API token                                  | Mapbox API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Mapbox secret API token                           | MapboxSecretApiToken                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| MaxMind License Key                               | MaxMind License Key                           | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| MessageBirdアクセスキー                            | messagebird-api-token                         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| MessageBird API client ID                         | MessageBird API client ID                     | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Meta access token                                 | Meta access token                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| New Relic ingest browser API token                | New Relic ingest browser API token            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| New Relic ingest browser API token v2             | New Relic ingest browser API token v2         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| New Relic REST API key                            | New Relic REST API Key                        | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| New Relic user API ID                             | New Relic user API ID                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| New RelicユーザーAPIキー                            | New Relic user API Key                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| npm access token                                  | npm access token                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Oculus access token                               | Oculus access token                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Okta APIトークン                                    | OktaAPIToken                                  | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Okta API Token (SSWS header)                      | OktaAPITokenHeader                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Oktaクライアントのシークレット                                | OktaClientSecret                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Onfido Live API Token                             | Onfido Live API Token                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| OpenAI APIキー                                    | open ai token                                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| OpenAI project key                                | OpenAiProjectKey                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| OpenAI service account key                        | OpenAiServiceAccountKey                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| OpenAI admin key                                  | OpenAiServiceAdminKey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| URL内のパスワード                                   | Password in URL                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| PGPプライベートキー                                   | PGP private key                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| PKCS8プライベートキー                                 | PKCS8 private key                             | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| PlanetScale APIトークン                             | Planetscale API token                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| PlanetScale App secret                            | PlanetscaleAppSecret                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| PlanetScale OAuth secret                          | PlanetscaleOAuthSecret                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| PlanetScaleパスワード                              | Planetscale password                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| PostHog Personal APIキー                          | PostHogPersonalAPIkey                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| PostHog Project APIキー                           | PostHogProjectAPIkey                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Postman APIトークン                                 | Postman API token                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | Both |
| Postman collection access key                     | PostmanCollectionAccessKey                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Pulumi APIトークン                                  | Pulumi API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| PyPiアップロードトークン                                 | PyPI upload token                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| RSAプライベートキー                                   | RSA private key                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| RubyGems APIトークン                                | Rubygem API token                             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| SegmentパブリックAPIトークン                          | Segment Public API token                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| SendGrid APIトークン                                | Sendgrid API token                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Shippo APIトークン                                  | Shippo API token                              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| ShippoテストAPIトークン                             | Shippo Test API token                         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Shopify Partner API token                         | ShopifyPartnerAPIToken                        | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Shopifyパーソナルアクセストークン                     | Shopify access token                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Shopifyプライベートアプリアクセストークン                  | Shopify private app access token              | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Shopify custom app access token                   | Shopify custom app access token               | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Shopify共有シークレット                             | Shopify shared secret                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Slack app configuration token                     | SlackAppConfigurationToken                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Slack app configuration refresh token             | SlackAppConfigurationRefreshToken             | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Slackアプリレベルトークン                             | SlackAppLevelToken                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| SlackボットユーザーOAuthトークン                        | Slack token                                   | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Slack Webhook                                     | Slack Webhook                                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| SonarQubeグローバル分析トークン                   | SonarQubeGlobalAnalysisToken                  | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| SonarQubeプロジェクト分析トークン                  | SonarQubeProjectAnalysisToken                 | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| SonarQubeユーザートークン                              | SonarQubeUserToken                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Splunk認証トークン                       | SplunkAuthToken                               | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Splunk HEC Token                                  | SplunkHECToken                                | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| SSH (DSA) プライベートキー                             | SSH (DSA) private key                         | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| SSH (EC) プライベートキー                              | SSH (EC) private key                          | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| SSHプライベートキー                                   | SSH private key                               | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Stripe live制限付きキー                        | StripeLiveRestrictedKey                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe liveシークレットキー                            | StripeLiveSecretKey                           | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe Live Shortシークレットキー                      | StripeLiveShortSecretKey                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe公開可能ライブキー                       | StripeLivePublishableKey                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe公開可能テストキー                       | StripeTestPublishableKey                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe制限付きテストキー                        | StripeTestRestrictedKey                       | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripeシークレットテストキー                            | StripeTestSecretKey                           | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Stripe Test Shortシークレットキー                      | StripeTestShortSecretKey                      | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| Tailscale OAuth client secret                     | TailscaleOauthClientSecret                    | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Tailscale API access token                        | TailscaleApiAccessToken                       | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< yes >}} | GitLab Secret Scanning |
| Tailscale personal authentication key             | TailscalePersonalAuthKey                      | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Tencent Cloud Secret ID                           | TencentCloudSecretID                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Twilio Account SID                                | Twilio Account SID                            | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Twilio APIキー                                    | Twilio API Key                                | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Twitch OAuthクライアントのシークレット                        | Twitch API token                              | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Typeformパーソナルアクセストークン                    | Typeform API token                            | {{< yes >}} | {{< no >}} | {{< no >}} | {{< yes >}} | GitLab Secret Scanning |
| VolcengineアクセスキーID                          | VolcengineAccessKeyID                         | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| WakaTime APIキー                                  | WakaTimeAPIKey                                | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Xトークン                                           | Twitter token                                 | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Yandex.Cloud AWS API互換性のあるアクセスシークレット     | Yandex.Cloud AWS API compatible Access Secret | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Yandex.Cloud API Key                              | Yandex.Cloud API Key                          | {{< yes >}} | {{< no >}} | {{< yes >}} | {{< no >}} | None |
| Yandex.Cloud IAM cookie v1-1                      | Yandex.Cloud IAM Cookie v1 - 1                | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |
| Yandex.Cloud IAM cookie v1-2                      | Yandex.Cloud IAM Cookie v1 - 2                | {{< yes >}} | {{< no >}} | {{< no >}} | {{< no >}} | None |

<!-- vale gitlab_base.SentenceSpacing = YES -->
<!-- vale gitlab_base.Spelling = YES -->
<!-- vale gitlab_docs.Capitalization = YES -->
