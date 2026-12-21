---
stage: AI Platform
group: AI Model Services
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: サポートされているLLMサービスプラットフォーム。
title: LLMプラットフォームを設定する
---

{{< details >}}

- プラン: Premium、Ultimate
- アドオン: GitLab Duo Enterprise
- 提供形態: GitLab Self-Managed、GitLab Dedicated、GitLab Dedicated for Government

{{< /details >}}

{{< history >}}

- GitLab 17.1で`ai_custom_model`[機能フラグ](../feature_flags/_index.md)とともに[導入](https://gitlab.com/groups/gitlab-org/-/work_items/12972)されました。デフォルトでは無効になっています。
- GitLab 17.5の[GitLab Self-Managedで有効](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/168171)になりました。
- GitLab 17.6で、GitLab Duo Enterpriseアドオンを必須とするように[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/171692)されました。
- 機能フラグ`ai_custom_model`は、GitLab 17.8で[削除](https://gitlab.com/gitlab-org/gitlab/-/work_items/498194)されました。
- GitLab 17.9で[一般提供](https://gitlab.com/groups/gitlab-org/-/work_items/15176)になりました。
- GitLab 18.0でGitLab Premiumを含むように[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/188263)されました。

{{< /history >}}

AIゲートウェイは、[LiteLLM](https://docs.litellm.ai/docs/providers)を通じて複数のLLMプロバイダーをサポートしています。GitLabでは、以下のプラットフォームの検証とテストを実施しています。

使用したいプラットフォームが一覧にない場合は、[イシュー526144](https://gitlab.com/gitlab-org/gitlab/-/work_items/526144)でフィードバックをお寄せください。

## 複数のモデルとプラットフォームを使用する {#use-multiple-models-and-platforms}

同じGitLabインスタンスで複数のモデルとプラットフォームを使用できます。

たとえば、ある機能ではAzure OpenAIを使用し、別の機能ではAWS Bedrock、またはvLLMを使用して提供されるセルフホストモデルを使用するように設定できます。

このセットアップにより、各ユースケースに最適なモデルとプラットフォームを柔軟に選択できます。使用するモデルは、サポート対象かつ互換性のあるプラットフォームで提供されている必要があります。

## セルフホストモデルのデプロイ {#self-hosted-model-deployments}

### vLLM {#vllm}

[vLLM](https://docs.vllm.ai/en/latest/index.html)は、LLM配信に最適化された高性能推論サーバーで、メモリ効率に優れています。モデル並列処理をサポートし、既存のワークフローと簡単に統合できます。

vLLMをインストールするには、[vLLMインストールガイド](https://docs.vllm.ai/en/latest/getting_started/installation/)を参照してください。[バージョンv0.18.1](https://github.com/vllm-project/vllm/releases/tag/v0.18.1)以降をインストールする必要があります。

vLLMを使用してGPT OSS 120Bを提供するための具体的なセットアップガイドについては、[vLLMでGPT OSS 120Bを提供する](vllm_gpt_oss_120b.md)を参照してください。

#### エンドポイントURLを設定する {#configuring-the-endpoint-url}

GitLabでOpenAI API互換プラットフォーム（vLLMなど）のエンドポイントURLを設定する場合:

- URLの末尾には`/v1`を付ける必要があります
- デフォルトのvLLM設定を使用している場合、エンドポイントURLは`https://<hostname>:8000/v1`になります
- サーバーがプロキシまたはロードバランサーの背後に設定されている場合、ポートを指定する必要がない場合があります。その場合、URLは`https://<hostname>/v1`になります

#### モデル名を取得する {#find-the-model-name}

モデルがデプロイされた後、GitLabのモデル識別子フィールドに使用するモデル名を取得するには、vLLMサーバーの`/v1/models`エンドポイントにクエリを実行します:

```shell
curl \
  --header "Authorization: Bearer API_KEY" \
  --header "Content-Type: application/json" \
  http://your-vllm-server:8000/v1/models
```

モデル名は、レスポンスの`data.id`フィールドの値です。

レスポンス例:

```json
{
  "object": "list",
  "data": [
    {
      "id": "Mixtral-8x22B-Instruct-v0.1",
      "object": "model",
      "created": 1739421415,
      "owned_by": "vllm",
      "root": "mistralai/Mixtral-8x22B-Instruct-v0.1",
      // Additional fields removed for readability
    }
  ]
}
```

この例では、モデルの`id`が`Mixtral-8x22B-Instruct-v0.1`の場合、GitLabのモデル識別子を`custom_openai/Mixtral-8x22B-Instruct-v0.1`として設定します。

詳細については、次のドキュメントを参照してください:

- vLLMでサポートされているモデルについては、[vLLMサポートモデルのドキュメント](https://docs.vllm.ai/en/latest/models/supported_models/)を参照してください。
- vLLMを使用してモデルを実行する場合に使用できるオプションについては、[エンジン引数に関するvLLMのドキュメント](https://docs.vllm.ai/en/stable/configuration/engine_args/)を参照してください。

#### Mistral-7B-Instruct-v0.2 {#mistral-7b-instruct-v02}

1. HuggingFaceからモデルをダウンロードする:

   ```shell
   git clone https://<your-hugging-face-username>:<your-hugging-face-token>@huggingface.co/mistralai/Mistral-7B-Instruct-v0.3
   ```

1. サーバーを実行する:

   ```shell
   vllm serve <path-to-model>/Mistral-7B-Instruct-v0.3 \
      --served_model_name <choose-a-name-for-the-model>  \
      --tokenizer_mode mistral \
      --tensor_parallel_size <number-of-gpus> \
      --load_format mistral \
      --config_format mistral \
      --tokenizer <path-to-model>/Mistral-7B-Instruct-v0.3
   ```

#### Mixtral-8x7B-Instruct-v0.1 {#mixtral-8x7b-instruct-v01}

1. HuggingFaceからモデルをダウンロードする:

   ```shell
   git clone https://<your-hugging-face-username>:<your-hugging-face-token>@huggingface.co/mistralai/Mixtral-8x7B-Instruct-v0.1
   ```

1. トークン設定の名前を変更する:

   ```shell
   cd <path-to-model>/Mixtral-8x7B-Instruct-v0.1
   cp tokenizer.model tokenizer.model.v3
   ```

1. モデルを実行する:

   ```shell
   vllm serve <path-to-model>/Mixtral-8x7B-Instruct-v0.1 \
     --tensor_parallel_size 4 \
     --served_model_name <choose-a-name-for-the-model> \
     --tokenizer_mode mistral \
     --load_format safetensors \
     --tokenizer <path-to-model>/Mixtral-8x7B-Instruct-v0.1
   ```

#### レイテンシーを削減するためにリクエストログを無効にする {#disable-request-logging-to-reduce-latency}

本番環境でvLLMを実行する場合、`--disable-log-requests`フラグを使用してリクエストログを無効にすると、レイテンシーを大幅に削減できます。

> [!note]
> このフラグは、詳細なリクエストログが不要な場合にのみ使用してください。

リクエストログを無効にすると、特に高負荷時に冗長なログによって発生するオーバーヘッドが最小限に抑えられ、パフォーマンスレベルの向上に役立ちます。

```shell
vllm serve <path-to-model>/<model-version> \
--served_model_name <choose-a-name-for-the-model>  \
--disable-log-requests
```

社内ベンチマークでは、この変更によって応答時間が大幅に改善されることが確認されています。

## クラウドホスト型モデルのデプロイ {#cloud-hosted-model-deployments}

GitLabは、以下のプロバイダーの検証およびテストを完了しています。AIゲートウェイは、[LiteLLM](https://docs.litellm.ai/docs/providers)と互換性のあるLLMプロバイダーをサポートしています。

- [AWS Bedrock](https://docs.aws.amazon.com/bedrock/latest/userguide/models-supported.html)
- [Amazon Bedrock Mantle](#configure-amazon-bedrock-mantle)
- [Gemini Enterprise Agent Platform](https://cloud.google.com/products/gemini-enterprise-agent-platform)
- [Azure OpenAI](#configure-azure-openai)
- [Anthropic](https://platform.claude.com/docs/en/about-claude/models/overview)
- [OpenAI](https://developers.openai.com/api/docs/models)

### AWS Bedrockでの認証を設定する {#configure-authentication-with-aws-bedrock}

AIゲートウェイでAWS Bedrockの認証を行うには、いくつかの方法があります。

前提条件: 

- Bedrockでは、モデルは初めて呼び出されたときに自動的に有効になります。詳細については、[Bedrockモデルアクセスに関するドキュメント](https://docs.aws.amazon.com/bedrock/latest/userguide/model-access.html)を参照してください。
- 適切なIAM権限を持つAWS認証情報が設定されていることを確認してください。

#### Amazon EKSとHelm Chart（推奨） {#amazon-eks-with-helm-chart-recommended}

AIゲートウェイのポッドが静的な認証情報を保存せずにAWS Bedrockに対して認証できるようにするには、IRSA（サービスアカウントのIAMロール）を使用します。

IRSAを使用してAmazon EKSの認証を設定すると、AIゲートウェイはIRSAロールから一時的な認証情報を自動的に取得します。

IRSAを使用してAmazon EKSに対して認証するには:

1. Bedrockモデルへのアクセスを許可するIAMポリシーを作成します。セキュリティを強化する必要がある場合は、アクセス対象を特定のモデルに制限できます:

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": [
           "bedrock:InvokeModel",
           "bedrock:InvokeModelWithResponseStream"
         ],
         "Resource": "arn:aws:bedrock:*::foundation-model/*"
       }
     ]
   }
   ```

   ```shell
   aws iam create-policy \
     --policy-name bedrock-ai-gateway-access \
     --policy-document file://bedrock-policy.json \
     --description "Bedrock access for AI Gateway"
   ```

1. オプション。アクセス制御をさらに厳格にするには、ワイルドカードを使用したリソース指定を、特定のモデルのAmazonリソースネーム（ARN）に置き換えます。これにより、GitLabの設定が変更されても、承認されたモデルにのみアクセスできるようになります。利用可能なモデルのARNについては、[Amazon BedrockモデルのIDに関するドキュメント](https://docs.aws.amazon.com/bedrock/latest/userguide/models-supported.html)を参照してください。

   ```json
   "Resource": [
     "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-5-sonnet-20241022-v2:0",
     "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-3-haiku-20240307-v1:0"
   ]
   ```

   > [!note]
   > モデルによっては、ARNの形式が異なる場合があります。たとえば、新しいモデルでは、基盤モデルのARNに加えて、推論プロファイルのARNが必要になる場合があります。特定のモデルのARN形式を確認するには、[Amazon BedrockモデルのIDに関するドキュメント](https://docs.aws.amazon.com/bedrock/latest/userguide/models-supported.html)を参照してください。

1. Amazon EKSのサービスアカウントが使用する、信頼ポリシーを持つIAMロールを作成します。以下の値を置き換えます:

   - `YOUR_ACCOUNT_ID`: AWSアカウントID。
   - `REGION`: Amazon EKSクラスターのリージョン（例: `us-east-1`）。
   - `YOUR_OIDC_ID`: Amazon EKSクラスターのOIDCプロバイダーID。
   - `NAMESPACE`: AIゲートウェイがデプロイされているKubernetesネームスペース。

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Principal": {
           "Federated": "arn:aws:iam::YOUR_ACCOUNT_ID:oidc-provider/oidc.eks.REGION.amazonaws.com/id/YOUR_OIDC_ID"
         },
         "Action": "sts:AssumeRoleWithWebIdentity",
         "Condition": {
           "StringEquals": {
             "oidc.eks.REGION.amazonaws.com/id/YOUR_OIDC_ID:sub": "system:serviceaccount:NAMESPACE:ai-gateway",
             "oidc.eks.REGION.amazonaws.com/id/YOUR_OIDC_ID:aud": "sts.amazonaws.com"
           }
         }
       }
     ]
   }
   ```

   ```shell
   # Create the role
   aws iam create-role \
     --role-name eks-ai-gateway-bedrock \
     --assume-role-policy-document file://trust-policy.json \
     --description "EKS IRSA role for AI Gateway to access Bedrock"
   ```

1. BedrockのIAMポリシーをこのロールにアタッチします:

   ```shell
   # Attach the role
   aws iam attach-role-policy \
     --role-name eks-ai-gateway-bedrock \
     --policy-arn arn:aws:iam::YOUR_ACCOUNT_ID:policy/bedrock-ai-gateway-access
   ```

1. Helmチャートを設定するには、IAMロールのアノテーションを指定してAIゲートウェイをインストールします:

   ```yaml
   serviceAccount:
     create: true
     name: ai-gateway
     annotations:
       eks.amazonaws.com/role-arn: arn:aws:iam::YOUR_ACCOUNT_ID:role/YOUR_ROLE_NAME
   extraEnvironmentVariables:
     - name: AWS_REGION
       value: us-east-1
   ```

詳細については、[IAM roles for service accounts](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html)を参照してください。

#### Dockerでのデプロイ {#docker-deployments}

AIゲートウェイコンテナを起動する際に、環境変数を使用してIAM認証情報を設定します:

```shell
docker run -d \
  -e AWS_ACCESS_KEY_ID=your-access-key \
  -e AWS_SECRET_ACCESS_KEY=your-secret-key \
  -e AWS_REGION=us-east-1 \
  -p 5052:5052 \
  registry.gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/model-gateway:self-hosted-vX.Y.Z-ee
```

IAMユーザーまたはロールには、Amazon EKSとHelmチャートのセクションで設定するものと同様のポリシーが必要です。

#### Kubernetesでのデプロイ {#kubernetes-deployments}

Amazon EKS以外のKubernetesクラスターでは、Kubernetes Secretsを使用してAWS認証情報を保存できます:

1. Kubernetes Secretsを作成します:

   ```shell
   kubectl create secret generic aws-credentials \
     --from-literal=access-key-id=YOUR_ACCESS_KEY_ID \
     --from-literal=secret-access-key=YOUR_SECRET_ACCESS_KEY \
     -n YOUR_NAMESPACE
   ```

1. シークレットを参照するようにHelmチャートを設定します:

   ```yaml
   extraEnvironmentVariables:
     - name: AWS_ACCESS_KEY_ID
       valueFrom:
         secretKeyRef:
           name: aws-credentials
           key: access-key-id
     - name: AWS_SECRET_ACCESS_KEY
       valueFrom:
         secretKeyRef:
           name: aws-credentials
           key: secret-access-key
     - name: AWS_REGION
       value: us-east-1
   ```

#### AWS Bedrockで使用するIAMロールを引き受ける {#assume-an-iam-role-with-aws-bedrock}

{{< history >}}

- GitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/259000)されました。

{{< /history >}}

デフォルトでは、AIゲートウェイは既存の認証情報（IRSAロールや環境変数など）を使用してBedrockを呼び出します。別のロール（別のAWSアカウントのロールなど）を使用してBedrockを呼び出すには、セルフホストモデルごとにIAMロールを指定します。AIゲートウェイは、自身の認証情報を使用し、AWS Security Token Service（STS）の[`AssumeRole`](https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRole.html)アクションを通じてそのロールを引き受けます。その後、AIゲートウェイは一時的な認証情報を使用してBedrockを呼び出します。

前提条件: 

- 管理者アクセス権があること。
- [AIゲートウェイがAWSで認証されていること](#configure-authentication-with-aws-bedrock)。AIゲートウェイの実行に使用されるAWS IDが、対象のロールに対して`sts:AssumeRole`を呼び出せること。

Bedrockを呼び出す際にIAMロールを引き受けるには:

1. 対象のAWSアカウントで、以下の信頼関係ポリシーを持つIAMロールを作成します。次のようにします。

   - `AI_GATEWAY_PRINCIPAL_ARN`を、AIゲートウェイの実行に使用されるAWS IDのARN（たとえば、IRSAロールの`arn:aws:iam::AI_GATEWAY_ACCOUNT_ID:role/eks-ai-gateway-bedrock`）に置き換えます。
   - `GITLAB_INSTANCE_ID`を、**引き受けるIAMロール**テキストボックスに表示されるGitLabインスタンスのIDに置き換えます。

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Principal": {
           "AWS": "AI_GATEWAY_PRINCIPAL_ARN"
         },
         "Action": "sts:AssumeRole",
         "Condition": {
           "StringEquals": {
             "sts:ExternalId": "GITLAB_INSTANCE_ID"
           }
         }
       }
     ]
   }
   ```

   AIゲートウェイは、ロールを引き受ける際に、インスタンスIDをSTSの外部IDとして送信します。この条件により、ロールのARNを知っている他のAIゲートウェイの顧客が、AIゲートウェイのIDを使用してそのロールを引き受けること（混乱した代理人問題）を防ぎます。インスタンスIDはシークレットではありません。

1. Bedrockモデルを呼び出せるようにするには、ロールに権限ポリシーをアタッチします。`Resource`のスコープを特定のモデルに制限できます:

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": [
           "bedrock:InvokeModel",
           "bedrock:InvokeModelWithResponseStream"
         ],
         "Resource": "arn:aws:bedrock:*::foundation-model/*"
       }
     ]
   }
   ```

1. AIゲートウェイが対象のロールとは異なるアカウントで実行されている場合は、IDベースのポリシーを使用して、AIゲートウェイのIDがそのロールに対して`sts:AssumeRole`を呼び出すことも許可してください:

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": "sts:AssumeRole",
         "Resource": "arn:aws:iam::ROLE_ACCOUNT_ID:role/YOUR_ROLE_NAME"
       }
     ]
   }
   ```

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**GitLab Duo**を選択します。
1. **GitLab Duoのモデルを設定**を選択します。
1. **Amazon Bedrock**プラットフォームについて、セルフホストモデルを追加または編集します。
1. オプション。**引き受けるIAMロール**テキストボックスに、ロールのARN（たとえば、`arn:aws:iam::123456789012:role/YOUR_ROLE_NAME`）を入力します。空のままにすると、AIゲートウェイは自身の認証情報を使用します。
1. オプション。**接続をテスト**を選択します。
1. **セルフホストモデルの追加**を選択します。

IAMロールとAPIキー（ベアラートークン）は併用できません。GitLabでは、APIキーが設定されているモデルにIAMロールを指定することはできません。また、AIゲートウェイは、両方が含まれるリクエストを拒否します。

> [!note]
> STS外部IDを送信するには、AIゲートウェイのバージョンに[Amazon Bedrockモデルにおける`AssumeRole`のサポート](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/merge_requests/7210)が含まれている必要があります。以前のバージョンのAIゲートウェイはSTSの外部IDを送信しないため、信頼ポリシーで`sts:ExternalId`が必須になっている場合は、ロールの引き受けに失敗します。

#### AWS BedrockのAPIキー {#aws-bedrock-api-keys}

IAM認証情報の代わりにAWS BedrockのAPIキーを使用するには:

1. [BedrockのAPIキーを作成します](https://docs.aws.amazon.com/bedrock/latest/userguide/api-keys-generate.html)
1. APIキーを含むKubernetes Secretsを作成します:

   ```shell
   kubectl create secret generic bedrock-api-key \
     --from-literal=token=YOUR_BEDROCK_API_KEY \
     -n YOUR_NAMESPACE
   ```

1. AIゲートウェイを設定します（`values.yaml`に追加します）:

   ```yaml
   extraEnvironmentVariables:
     - name: AWS_BEARER_TOKEN_BEDROCK
       valueFrom:
         secretKeyRef:
           name: bedrock-api-key
           key: token
     - name: AWS_REGION
       value: us-east-1
   ```

#### プライベートVPCエンドポイント {#private-vpc-endpoints}

VPC内のプライベートBedrockエンドポイントを使用するには、`AWS_BEDROCK_RUNTIME_ENDPOINT`環境変数を設定します。

Helmを使用したデプロイの場合:

```yaml
extraEnvironmentVariables:
  - name: AWS_BEDROCK_RUNTIME_ENDPOINT
    value: https://bedrock-runtime.us-east-1.amazonaws.com
```

Dockerデプロイの場合:

```shell
docker run -d \
  -e AWS_BEDROCK_RUNTIME_ENDPOINT=https://bedrock-runtime.us-east-1.amazonaws.com \
  -e AWS_REGION=us-east-1 \
  # ... other configuration
```

VPCエンドポイントには、次の形式を使用します: `https://vpce-{vpc-endpoint-id}-{service-name}.{region}.vpce.amazonaws.com`

#### Bedrockのガードレール {#bedrock-guardrails}

{{< history >}}

- GitLab 19.0で[導入](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/merge_requests/4715)されました。

{{< /history >}}

Amazon Bedrockガードレールを使用すると、Bedrockモデルへのリクエストに対して安全性とプライバシー制御を適用できます。

これらのガードレールを適用するには、`AIGW_BEDROCK_GUARDRAIL_CONFIG`環境変数の値を、以下のフィールドを含むJSONオブジェクトに設定します:

| フィールド                 | 説明 |
|-----------------------|-------------|
| `guardrailIdentifier` | AWSアカウント内のガードレールのID。単純なID（`abc123`）または完全なARN（`arn:aws:bedrock:us-east-1:123456789012:guardrail/abc123`）を指定できます。 |
| `guardrailVersion`    | 適用するガードレールのバージョン。`1`に設定します。 |
| `trace`               | レスポンスにトレース情報を含めるかどうか。`enabled`または`disabled`に設定できます。 |

> [!note]
> ガードレールがリクエストをブロックした場合、ユーザーに返されるメッセージは、GitLabが提供するメッセージではなく、AWS Bedrockのガードレールで設定されたカスタムブロックメッセージです。ユーザーに適切なガイダンスが表示されるように、AWSコンソールでガードレールのブロックメッセージを設定してください。

Helmを使用したデプロイの場合、環境変数を次のように設定します:

```yaml
extraEnvironmentVariables:
  - name: AIGW_BEDROCK_GUARDRAIL_CONFIG
    value: '{"guardrailIdentifier": "<guardrail_id>", "guardrailVersion": "1", "trace": "disabled"}'
```

Dockerを使用したデプロイの場合:

```shell
docker run -d \
  -e AIGW_BEDROCK_GUARDRAIL_CONFIG='{"guardrailIdentifier": "<guardrail_id>", "guardrailVersion": "1", "trace": "disabled"}' \
  # ... other configuration
```

詳細については、[Amazon Bedrockガードレールに関するドキュメント](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html)を参照してください。

### Amazon Bedrock Mantleを設定する {#configure-amazon-bedrock-mantle}

{{< details >}}

- ステータス: ベータ版

{{< /details >}}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/22787)されました（[ベータ](../../policy/development_stages_support.md#beta)版として）。
- 2026年9月16日に、GPT-5以降のモデルがサポート対象に[追加](https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/merge_requests/6956)されました。

{{< /history >}}

[Amazon Bedrock Mantle](https://docs.aws.amazon.com/bedrock/latest/userguide/bedrock-mantle.html)は、AWSが提供するOpenAI API互換の推論サービスです。他のOpenAI互換エンドポイントと同様に、APIプラットフォームを使用してAmazon Bedrock Mantleを設定します。

次のモデルは、Amazon Bedrock Mantleで検証およびサポートされています:

| モデル | モデル識別子 |
|-------|------------------|
| GPT-5.4 | `bedrock_mantle/openai.gpt-5.4` |
| GPT-5.5 | `bedrock_mantle/openai.gpt-5.5` |
| GPT-5.6 Luna | `bedrock_mantle/openai.gpt-5.6-luna` |
| GPT-5.6 Sol | `bedrock_mantle/openai.gpt-5.6-sol` |
| GPT-5.6 Terra | `bedrock_mantle/openai.gpt-5.6-terra` |
| GPT-6 Astra | `bedrock_mantle/openai.gpt-6-astra` |
| GPT-6 Luna | `bedrock_mantle/openai.gpt-6-luna` |
| GPT-6 Sol | `bedrock_mantle/openai.gpt-6-sol` |
| GPT-6.1 Sol | `bedrock_mantle/openai.gpt-6.1-sol` |
| GPT OSS 120B | `bedrock_mantle/openai.gpt-oss-120b` |

AIゲートウェイは、GPT-5以降のモデルに対するリクエストを、Amazon Bedrock MantleのResponses APIに送信します。すべてのモデルに同じ`bedrock_mantle/`プレフィックスを使用してください。

Amazon Bedrock Mantleでは、Anthropicモデルはサポートされていません。Amazon Bedrock Mantleは、これらのモデルをAnthropic Messages API経由でのみ提供しますが、AIゲートウェイはこのプラットフォームではそのAPIを使用しません。AWSでAnthropicモデルを使用するには、代わりに[Amazon Bedrockモデルを追加](configure_duo_features.md#add-an-amazon-bedrock-model)してください。

Amazon Bedrock Mantleモデルを設定するには、次の値を指定して[セルフホストモデルを追加](configure_duo_features.md#add-a-self-hosted-model)します:

- **モデルファミリー**には、モデルに一致するファミリーを選択します。OpenAIモデルの場合は、**GPT**を選択します。
- **エンドポイント**には、`https://bedrock-mantle.<region>.api.aws/v1`の形式でリージョンのエンドポイントを入力します（例: `https://bedrock-mantle.us-east-1.api.aws/v1`）。
- **モデル識別子**については、`bedrock_mantle/`プレフィックスを使用します（例: `bedrock_mantle/openai.gpt-oss-120b`）。
- **APIキー**には、Amazon Bedrock MantleのAPIキーを入力します。詳細については、[AWS BedrockのAPIキー](#aws-bedrock-api-keys)を参照してください。

### Azure OpenAIを設定する {#configure-azure-openai}

[Azure OpenAI](https://learn.microsoft.com/en-us/azure/foundry/foundry-models/concepts/models-sold-directly-by-azure?tabs=global-standard&pivots=azure-openai)は、Chat Completions APIと[Responses API](https://learn.microsoft.com/en-us/azure/foundry/openai/how-to/responses)を通じてモデルを提供します。ほとんどのモデルはChat Completions APIをサポートしています。一部の新しいモデルはResponses APIでのみ利用できます。

Azure OpenAIモデルを設定するには、次の値を指定して[セルフホストモデルを追加](configure_duo_features.md#add-a-self-hosted-model)します:

- **モデルファミリー**には、モデルに一致するファミリーを選択します。GPT-5の場合は、**GPT**を選択します。
- **エンドポイント**には、`https://<resource-name>.openai.azure.com`形式でAzure OpenAIリソースのエンドポイントを入力します。パスやAPIバージョンは追加しないでください。
- **モデル識別子**には、`azure/`プレフィックスの後にデプロイ名を指定します（たとえば、`azure/gpt-4o`）。この識別子を使用すると、リクエストがChat Completions APIに送信されます。代わりにResponses APIにリクエストを送信するには、[Responses APIを使用する](#use-the-responses-api)を参照してください。
- **APIキー**には、Azure OpenAIリソースのAPIキーを入力します。

#### Responses APIを使用する {#use-the-responses-api}

Responses APIでのみ利用できるデプロイには、`azure/responses/`プレフィックスを使用します。**モデル識別子**には、プレフィックスの後にデプロイ名を入力します（たとえば、`azure/responses/gpt-5`）。

AIゲートウェイは、リソースの`/openai/responses`パスにリクエストを送信します。AIゲートウェイは、各リクエストをResponses APIの形式に変換し、レスポンスを元の形式に変換します。この変換では、ストリーミングレスポンスとツール呼び出しがサポートされています。2つのAPI間で形式を変換するためのプロキシは必要ありません。

### Gemini Enterprise Agent Platformで認証を設定する {#configure-authentication-with-gemini-enterprise-agent-platform}

Gemini Enterprise Agent Platformのモデルを使用するには、AIゲートウェイインスタンスを認証する必要があります。次のいずれかの方法を使用できます:

- Dockerコンテナの起動時に環境変数をエクスポートします。これを行うには、AIゲートウェイコンテナの実行時に次の環境変数を設定します:

  ```shell
  GOOGLE_APPLICATION_CREDENTIALS=/path/to/application_default_credentials.json
  VERTEXAI_PROJECT=<gcp-project-id>
  VERTEXAI_LOCATION=global # or any specific location, e.g., "europe-west1"
  ```

- Google Cloud RunでAIゲートウェイコンテナを実行し、[Cloud Runのサービスアカウント](https://docs.litellm.ai/docs/providers/vertex#using-gcp-service-account)を使用してGemini Enterprise Agent Platformにアクセスします。

## 関連トピック {#related-topics}

- [サポートされているモデルとハードウェア要件に関するドキュメント](supported_models_and_hardware_requirements.md)。
- [Amazon Bedrockでサポートされている基盤モデル](https://docs.aws.amazon.com/bedrock/latest/userguide/models-supported.html)
- [AWS IAMのベストプラクティス](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [Amazon Bedrockのセキュリティ](https://docs.aws.amazon.com/bedrock/latest/userguide/security.html)
- 設定情報については、次のドキュメントを参照してください:
  - [Anthropic APIの概要](https://platform.claude.com/docs/en/api/overview)
  - [OpenAI APIの概要](https://developers.openai.com/api/docs)
  - [Azure OpenAIモデルの操作](https://learn.microsoft.com/en-us/azure/foundry/openai/how-to/working-with-models?tabs=powershell)
