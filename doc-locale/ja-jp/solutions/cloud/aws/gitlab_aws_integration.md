---
stage: Solutions Architecture
group: Solutions Architecture
info: This page is owned by the Solutions Architecture team.
description: GitLabとAWSのインテグレーションソリューションのインデックス。
title: AWSと統合する
---

GitLabとAWSを統合する方法について学びます。

このコンテンツは、GitLabチームメンバーだけでなく、より広範なコミュニティのメンバーも対象としています。

特に記載がない限り、このコンテンツはすべてGitLab.comとGitLab Self-Managedインスタンスの両方に適用されます。

GitLabとAWSのインテグレーションには、一般的な設定、GitLabまたはAWSの組み込み機能、専用ソリューションを使用できます。

| テキストタグ                 | 設定/組み込み/ソリューション                             | サポート/メンテナンス                                          |
| ------------------------ | ------------------------------------------------------------ | ------------------------------------------------------------ |
| `[AWS Configuration]`    | 既存のAWS機能の設定によるインテグレーション       | AWS                                                          |
| `[GitLab Configuration]` | 既存のGitLab機能の設定によるインテグレーション    | GitLab                                                       |
| `[AWS Built]`            | AWSインテグレーションに対応するため、プロダクトチームがAWSに組み込んだもの    | AWS                                                          |
| `[GitLab Built]`         | AWSインテグレーションに対応するため、プロダクトチームがGitLabに組み込んだもの | GitLab                                                       |
| `[AWS Solution]`         | AWSまたはAWSパートナーがソリューションのサンプルとして構築したもの             | コミュニティ/サンプル                                            |
| `[GitLab Solution]`      | GitLabまたはGitLabパートナーがソリューションのサンプルとして構築したもの       | コミュニティ/サンプル                                            |
| `[CI Solution]`          | 少なくとも一部はGitLab CIを使用して構築されているため <br />より顧客がカスタマイズ可能です。 | `[CI Solution]`とタグ付けされた項目は <br />他のタグのいずれか <br />メンテナンスステータスを示すものです。 |

## 開発アクティビティ向けインテグレーション {#integrations-for-development-activities}

以下のインテグレーションは、GitLabを使用したアプリケーションワークロードのビルドおよびAWSへのデプロイに関連しています。

### SCMインテグレーション {#scm-integrations}

#### AWS CodeStar Connectionインテグレーション {#aws-codestar-connection-integrations}

[2023/8/14 AWSによるGitLab.com向けリリース発表](https://aws.amazon.com/about-aws/whats-new/2023/08/aws-codepipeline-supports-gitlab/)

[2023/12/28 AWSリリースのお知らせ（GitLab Self-Managed / GitLab Dedicated向け）](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)

**AWS CodeStar Connections** \- 複数のAWSサービスへのSCM接続を有効にします。[GitLabを設定する](https://docs.aws.amazon.com/dtconsole/latest/userguide/connections-create-gitlab.html)。[サポートされているプロバイダー](https://docs.aws.amazon.com/dtconsole/latest/userguide/supported-versions-connections.html)。[サポートされているAWSサービス](https://docs.aws.amazon.com/dtconsole/latest/userguide/integrations-connections.html) \- それぞれがGitLabをサポートするために更新が必要になる場合があります。そのため、GitLabをサポートするサブセットを次に示します。これはGitLab.com、GitLab Self-Managed、GitLab Dedicatedで動作します。AWS CodeStar ConnectionsはすべてのAWSリージョンで利用できるわけではありません。除外リストは[こちらに記載](https://docs.aws.amazon.com/codepipeline/latest/userguide/action-reference-CodestarConnectionSource.html)されています。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`

[AWS CodeStar Connectionインテグレーションの解説動画（1分）](https://youtu.be/f7qTSa_bNig)

AWSアカウント内のCodeStar Connectionで直接サポートされているAWSサービス:

- **AWS Service Catalog**はCodeStar Connectionsを直接継承します。アカウント内に作成された任意のGitLab CodeStar Connectionを使用するだけであるため、GitLabに関する特定のドキュメントはありません。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`
- **AWS Proton**はCodeStar Connectionsを直接継承します。アカウント内に作成された任意のGitLab CodeStar Connectionを使用するだけであるため、GitLabに関する特定のドキュメントはありません。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`
- **AWS CodeBuild** - [GitLab.com、Self-ManagedおよびDedicated向け - ドキュメントタブをここでクリックしてください](https://docs.aws.amazon.com/codebuild/latest/userguide/create-project-console.html#create-project-console-source)。（[2024/03/26](https://aws.amazon.com/about-aws/whats-new/2024/03/aws-codebuild-gitlab-gitlab-self-managed/)）`[AWS Built]`

ドキュメントとリファレンス:

- [GitLab CodeStar ConnectionをGitLab.comプロジェクトに作成する](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-gitlab-managed.html)
- [AWS CodeStar ConnectionをGitLab Self-ManagedまたはGitLab Dedicated向けに作成する](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-gitlab-managed.html)（AWSからのインターネットIngressを許可するか、VPC接続を使用する必要があります）

#### AWS CodePipelineインテグレーション {#aws-codepipeline-integrations}

[AWS CodePipelineインテグレーション](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-gitlab.html) - GitLabをCodePipelineのCodeStar Connectionsソースとして使用することで、追加のAWSサービスインテグレーションを利用できます。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`

AWS CodePipelineインテグレーションによってサポートされているAWSサービス:

- **Amazon SageMaker MLOps Projects**は、[こちらに記載されているように](https://docs.aws.amazon.com/sagemaker/latest/dg/sagemaker-projects-walkthrough-3rdgit.html#sagemaker-proejcts-walkthrough-connect-3rdgit)、CodePipeline経由で作成されます。アカウント内に作成された任意のGitLab CodeStar Connectionを使用するだけであるため、GitLabに関する特定のドキュメントはありません。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`

ドキュメントとリファレンス:

- [GitLab.comプロジェクトへのGitLab CodePipelineインテグレーションを作成する](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-gitlab-managed.html)
- [GitLab Self-ManagedまたはGitLab Dedicated向けのAWS CodePipelineインテグレーションを作成する](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-gitlab-managed.html)（AWSからのインターネットIngressを許可するか、VPC接続を使用する必要があります）

#### GitLabではまだサポートされていない、CodeStar Connections対応のAWSサービス {#codestar-connections-enabled-aws-services-that-are-not-yet-supported-for-gitlab}

- **AWS CloudFormation**によるパブリック拡張機能の公開 - まだサポートされていません。`[AWS Built]`
- **Amazon CodeGuru Reviewerリポジトリ** - まだサポートされていません。`[AWS Built]`
- **AWS App Runner** - まだサポートされていません。`[AWS Built]`

#### AWSサービスにおけるカスタムGitLabインテグレーション {#custom-gitlab-integration-in-aws-services}

- **Amazon SageMakerノートブック**では、[GitクローンURLを使用してGitリポジトリを指定できます](https://docs.aws.amazon.com/sagemaker/latest/dg/nbi-git-resource.html)。また、シークレットの設定にも対応しているため、GitLabを設定できます。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Configuration]`
- **AWS Amplify** \- AWS Amplifyチームによって設計された[Gitインテグレーションメカニズムを使用します](https://docs.aws.amazon.com/amplify/latest/userguide/getting-started.html)。`[AWS Built]`
- **AWS Glueノートブックジョブ**では、「ジョブ」レベルでのパーソナルアクセストークン（PAT）認証を使用するGitLabリポジトリURLがサポートされています。（[2022/10/03](https://aws.amazon.com/about-aws/whats-new/2022/10/aws-glue-git-integration/)）[GitLabの設定に関するAWSドキュメント](https://docs.aws.amazon.com/glue/latest/dg/edit-job-add-source-control-integration.html) `[AWS Configuration]`

#### その他のSCMインテグレーションオプション {#other-scm-integration-options}

- [GitLabからCodeCommitへのプッシュミラーリング](../../../user/project/repository/mirror/push.md#set-up-a-push-mirror-from-gitlab-to-aws-codecommit)の回避策により、GitLabリポジトリでCodePipeline SCMトリガーを活用できます。GitLabでは、CodePipelineのS3トリガーとコンテナトリガーをすでに活用できます。この回避策により、文書化された時点から、CodePipelineの機能を利用できるようになりました。（2020/06/06）`[GitLab Configuration]`

継続的デプロイ（CD）固有のインテグレーションも用意されています。詳細については、以下の[CDおよび運用インテグレーション](#cd-and-operations-integrations)を参照してください。

### CIインテグレーション {#ci-integrations}

- **キー、IAM、OIDC/JWTを使用してGitLab RunnerからAWSサービスに認証する直接CIインテグレーション**
- **GitLab CIを使用するAmazon CodeGuru Reviewer CIワークフロー** - 実行可能ですが、まだ文書化されていません。`[AWS Solution]` `[CI Solution]`
- [GitLab CIを使用するAmazon CodeGuru Secure Scanning](https://docs.aws.amazon.com/codeguru/latest/security-ug/get-started-gitlab.html)（[2022/06/13](https://aws.amazon.com/about-aws/whats-new/2023/06/amazon-codeguru-security-available-preview/)）`[AWS Solution]` `[CI Solution]`

### CDおよび運用インテグレーション {#cd-and-operations-integrations}

- **AWS CodeDeploy Integration** - 前述のSCMインテグレーションで説明したCodePipelineサポートを通じて提供されます。この機能により、GitLabは、[この一覧に記載されているAWSの高度なデプロイサブシステム](https://docs.aws.amazon.com/codepipeline/latest/userguide/integrations-action-type.html#integrations-deploy)と連携できます。（[2023/12/28](https://aws.amazon.com/about-aws/whats-new/2023/12/codepipeline-gitlab-self-managed/)）`[AWS Built]`
- **AWS SAM Pipelines** - [GitLab向けパイプラインサポート](https://aws.amazon.com/about-aws/whats-new/2021/07/simplify-ci-cd-configuration-serverless-applications-your-favorite-ci-cd-system-public-preview/)。（2021/7/31）
- [アプリケーションデプロイ用にAmazon EKSクラスターを統合する](../../../user/infrastructure/clusters/connect/new_eks_cluster.md)。`[GitLab Built]`
- [GitLabがビルドアーティファクトをCodePipelineによって監視されているS3の場所にプッシュ](https://docs.aws.amazon.com/codepipeline/latest/userguide/pipelines-about-starting.html#change-detection-methods) `[AWS Built]`
- [GitLabがコンテナをCodePipelineによって監視されているAWS ECRにプッシュ](https://docs.aws.amazon.com/codepipeline/latest/userguide/pipelines-about-starting.html#change-detection-methods) `[AWS Built]`
- [GitLab.comのコンテナレジストリを、プルスルーキャッシュルールを介してAWS ECRのアップストリームレジストリとして使用する](https://docs.aws.amazon.com/AmazonECR/latest/userguide/pull-through-cache-creating-rule.html) [設定チュートリアル](tutorials/aws_ecr_pull_through_cache.md) `[AWS Built]`

## 特定の開発フレームワークまたはエコシステムの開発とデプロイのためのエンドツーエンドソリューション {#end-to-end-solutions-for-development-and-deployment-of-specific-development-frameworks-or-ecosystems}

一般的に、これらのソリューションでは、特定の開発フレームワークについてエンドツーエンドの機能を示します。GitLabとAWSを組み合わせて使用する価値を余すところなく伝えるために、関連するすべてのインテグレーション手法を活用しています。

### Serverless {#serverless}

- [エンタープライズDevOpsブループリント: Serverless Framework Apps on AWS](https://gitlab.com/guided-explorations/aws/serverless/serverless-framework-aws) \- 動作する例コードとチュートリアル。`[GitLab Solution]` `[CI Solution]`
  - [チュートリアル: Serverless FrameworkのAWSへのデプロイとGitLab Serverless SASTスキャン](https://gitlab.com/guided-explorations/aws/serverless/serverless-framework-aws/-/blob/master/TUTORIAL.md) `[GitLab Solution]` `[CI Solution]`
  - [チュートリアル: GitLabセキュリティポリシー承認ルールとマネージドDevOps環境を使用した安全なServerless Framework開発](https://gitlab.com/guided-explorations/aws/serverless/serverless-framework-aws/-/blob/prod/TUTORIAL2-SecurityAndManagedEnvs.md?ref_type=heads) `[GitLab Solution]` `[CI Solution]`

### Terraform {#terraform}

- [エンタープライズDevOpsブループリント: TerraformのAWSへのデプロイ](https://gitlab.com/guided-explorations/aws/terraform/terraform-web-server-cluster)
  - [チュートリアル: TerraformのAWSへのデプロイとGitLab IaC SASTスキャン](https://gitlab.com/guided-explorations/aws/terraform/terraform-web-server-cluster/-/blob/prod/TUTORIAL.md) `[GitLab Solution]` `[CI Solution]`
  - [GitLabセキュリティポリシー承認ルールとマネージドDevOps環境を使用したAWSへのTerraformのデプロイ](https://gitlab.com/guided-explorations/aws/terraform/terraform-web-server-cluster/-/blob/prod/TUTORIAL2-SecurityAndManagedEnvs.md) `[GitLab Solution]` `[CI Solution]`

### CloudFormation {#cloudformation}

[CloudFormationの開発とデプロイ（GitLabライフサイクルマネージドDevOps環境の動作コードを使用）](https://gitlab.com/guided-explorations/aws/cloudformation-deploy) `[GitLab Solution]` `[CI Solution]`

### CDK {#cdk}

- [AWS CDKを使用したGitLabパイプラインにおけるクロスアカウントデプロイの構築](https://aws.amazon.com/blogs/apn/building-cross-account-deployment-in-gitlab-pipelines-using-aws-cdk/) `[AWS Solution]` `[CI Solution]`

### .NET on AWS {#net-on-aws}

- [AWS上で.NET Framework 4.x Runnerをスケールするための動作するサンプルコード](https://gitlab.com/guided-explorations/aws/dotnet-aws-toolkit) `[GitLab Solution]` `[CI Solution]`
- [.NET Framework 4.xプロジェクトのコードとビルドに関する解説ビデオ](https://www.youtube.com/watch?v=_4r79ZLmDuo) `[GitLab Solution]` `[CI Solution]`

## GitLabとAWSのシステム間インテグレーション {#system-to-system-integration-of-gitlab-and-aws}

AWS Identity Provider（IDP）は、GitLabへの認証に使用するよう設定できます。また、GitLabをAWSアカウントに対するIDPとして機能させることもできます。

GitLab.comのトップレベルグループは「ネームスペース」とも呼ばれます。会社名にちなんで名前を付けることが、GitLab.comで組織のテナントを設定するための最初のステップです。ネームスペースには、SSOのような特別な機能を設定でき、それによってIDPをGitLabに統合できます。

### GitLabとAWS間のユーザー認証と認可 {#user-authentication-and-authorization-between-gitlab-and-aws}

- [GitLab.comグループのSAML SSO](../../../user/group/saml_sso/_index.md) `[GitLab Configuration]` - GitLab.comのみ
- [GitLabとLDAPのインテグレーション](../../../administration/auth/ldap/_index.md) `[GitLab Configuration]` - GitLab Self-Managedのみ

### Runnerワークロードの認証と認可インテグレーション {#runner-workload-authentication-and-authorization-integration}

- [OpenIDおよびJWT認証を使用するRunnerジョブ認証](../../../ci/cloud_services/aws/_index.md)。`[GitLab Built]`
  - [GitLabとAWS間のOpenID Connectを設定する](https://gitlab.com/guided-explorations/aws/configure-openid-connect-in-aws) `[GitLab Solution]` `[CI Solution]`
  - [GitLabとECSを使用したOIDCとマルチアカウントデプロイ](https://gitlab.com/guided-explorations/aws/oidc-and-multi-account-deployment-with-ecs) `[GitLab Solution]` `[CI Solution]`

## AWSにデプロイされたGitLabインフラストラクチャワークロード {#gitlab-infrastructure-workloads-deployed-on-aws}

GitLabは最大500ユーザーまでは単一のボックスにデプロイできますが、50,000ユーザーなどの非常に大規模なユーザー数に対応するために水平スケールすると、複雑な多層プラットフォームへと拡張されるため、AWSにデプロイするメリットが大きくなります。GitLabは、AWSサービスをバックエンドとして使用する場合にサポートされており、定期的にテストされています。GitLabは、従来のスケーリングではEC2にデプロイでき、クラウドネイティブハイブリッド実装ではAWS EKSにデプロイできます。ハイブリッドと呼ばれるのは、Gitに共通するワークロードの特性（およびGitプロセスがその多様なワークロードを処理する方法）により、特定のサービスレイヤーをコンテナクラスターに配置できないためです。

### GitLabインスタンスのコンピューティングおよび運用インテグレーション {#gitlab-instance-compute--operations-integration}

- AWSにGitLab Self-Managedをインストールする
  - [GitLabをデプロイする際に使用できるAWSサービス](gitlab_instance_on_aws.md)
  - GitLab単一EC2インスタンス。`[GitLab Built]`
    - [5シートのAWSマーケットプレイスサブスクリプションを使用する](gitlab_single_box_on_aws.md#marketplace-subscription)
    - [準備済みのAMIを使用する](gitlab_single_box_on_aws.md#official-gitlab-releases-as-amis) - Enterprise Editionには独自ライセンスの持ち込み（BYOL）を使用します。
  - AWS EKSおよびPaaS上でスケールされたGitLabクラウドネイティブハイブリッド。`[GitLab Built]`
    - [GitLab Environment Toolkit（GET）を使用する](https://gitlab.com/gitlab-org/gitlab-environment-toolkit) - `[GitLab Solution]`
  - AWS EC2およびPaaS上でスケールされたGitLabインスタンス。`[GitLab Built]`
    - [GitLab Environment Toolkit（GET）を使用する](https://gitlab.com/gitlab-org/gitlab-environment-toolkit) - `[GitLab Solution]`
- GitLab Self-Managed Prometheusメトリクス向け[Amazon Managed Grafana](https://docs.aws.amazon.com/grafana/latest/userguide/gitlab-AMG-datasource.html)。`[AWS Built]`

### AWSコンピューティング上のRunner {#gitlab-runner-on-aws-compute}

- [GitLab Runner Autoscaler](https://docs.gitlab.com/runner/runner_autoscale/) - GitLab Runnerチームが構築したコアテクノロジー。`[GitLab Built]`
- [GitLab Runner Infrastructure Toolkit（GRIT）](https://gitlab.com/gitlab-org/ci-cd/runner-tools/grit) - GitLab Runnerチームが管理するマネージドInfrastructure as Code。GitLab Runner Autoscalerなどをデプロイするために必要です。`[GitLab Built]`
- [AWS EC2上でのRunnerのオートスケール](https://docs.gitlab.com/runner/configuration/runner_autoscale_aws/)。`[GitLab Built]`
- [GitLab HA Scaling Runner Vending Machine for AWS EC2 ASG](https://gitlab.com/guided-explorations/aws/gitlab-runner-autoscaling-aws-asg/)。`[GitLab Solution]`
  - Runnerベンディングマシンのトレーニングリソース。
- [GitLab EKS Fargate Runners](https://gitlab.com/guided-explorations/aws/eks-runner-configs/gitlab-runner-eks-fargate/-/blob/main/README.md)。`[GitLab Solution]`
