---
stage: AI Clients
group: Developer Clients
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLab Duo Agent Platformをターミナルで利用できるようにするコマンドラインインターフェースツールです。
title: GitLab Duo CLI（`duo`）
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< collapsible title="モデル情報" >}}

- [デフォルトLLM](../duo_agent_platform/model_selection.md#default-models)
- [セルフホストモデル対応のGitLab Duo](../../administration/gitlab_duo_self_hosted/_index.md)で利用可能

{{< /collapsible >}}

{{< history >}}

- GitLab 18.9で[実験的機能](../../policy/development_stages_support.md#experiment)として導入されました。
- GitLab 18.9リリース時に、`glab` 1.87.0で実験的機能としてGitLab CLIに[追加](https://gitlab.com/gitlab-org/cli/-/merge_requests/2838)されました。
- GitLab 18.11で実験的機能からベータ版に[変更](https://gitlab.com/groups/gitlab-org/-/work_items/19716)されました。
- GitLab 19.2で、GitLab Duo CLI 9.0.0として[一般提供](https://gitlab.com/groups/gitlab-org/-/work_items/19717)になりました。

{{< /history >}}

GitLab Duo CLIは、GitLab Duo Agent Platformをターミナルで利用できるコマンドラインインターフェースツールです。どのオペレーティングシステムやエディタでも使用でき、CLIを使用してコードベースに関する複雑な質問をしたり、ユーザーに代わって自律的にアクションを実行させたりできます。

GitLab 19.4以降、GitLab Duo CLIは[Developer Flow](../project/merge_requests/developer.md#use-the-flow-in-the-gitlab-duo-cli)を使用します。これは、GitLab UIでイシューからマージリクエストを作成するのと同じフローです。このフローは、インタラクティブモードとヘッドレスモードの両方で、CLIを実行する場所で実行されます。

GitLab Duo CLIは、以下を支援します:

- コードベースの構造、複数ファイルにまたがる機能、個々のコードスニペットを理解する。
- コードを作成、変更、リファクタリング、モダナイズする。
- エラーのトラブルシューティングを行い、コードの問題を修正する。
- CI/CD設定を自動化し、パイプラインエラーのトラブルシューティングを行い、パイプラインを最適化する。
- 複数ステップの開発タスクを自律的に実行する。

> [!note]
> GitLab Duo CLIは現在、一般提供されています。一般提供されているすべての機能を利用するには、GitLab Duo CLI 9.0.0以降に更新してください。

[GitLab CLI](https://docs.gitlab.com/cli/)（`glab`）を使用してGitLab Duo CLIを利用するか、GitLab Duo CLI（`duo`）をスタンドアロンのAIツールとしてインストールして使用できます。

GitLab Duo CLIには、2つのモードがあります:

- インタラクティブモード: GitLab UIまたはエディタ拡張機能内のGitLab Duo Chatと同様のチャットエクスペリエンスを提供します。ビルドモードとプランモードをサポートします。
- ヘッドレスモード: Runner、スクリプト、その他の自動化されたワークフローで非インタラクティブに使用できます。

また、`chat-rules.md`、`AGENTS.md`、`SKILL.md`ファイルなど、GitLab Duo Agent Platform用に設定された[カスタム指示](../duo_agent_platform/customize/_index.md)もサポートしています。

## 始める {#get-started}

1. GitLab Duo CLIを[インストールしてセットアップします](set_up.md)。
1. インタラクティブモードまたはヘッドレスモードでGitLab Duo CLIを[使用します](use.md)。
1. ワークフローやユースケースに合わせて、GitLab Duo CLIを[カスタマイズします](customize.md)。
1. 自分用に[設定](settings.md)を変更するか、組織に対して強制します。
1. GitLab Duo CLIの使用方法について詳しくは、[リファレンスドキュメント](reference.md)を参照してください。

## GitLab Duo CLIアクセスの管理 {#manage-gitlab-duo-cli-access}

{{< details >}}

- 提供形態: GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 19.2で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/242250)されました。

{{< /history >}}

デフォルトでは、GitLab Duo CLIへのアクセスはオンになっています。

GitLab Self-ManagedおよびGitLab Dedicatedでは、インスタンスに対してGitLab Duo CLIへのアクセスをオンまたはオフにできます。

前提条件: 

- 管理者である必要があります。

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="GitLab Duo" >}}を選択します。
1. {{< ui text="設定の変更" >}}を選択します。
1. {{< ui text="GitLab Duo CLI" >}}の下にある{{< ui text="GitLab Duo CLIアクセスを有効にする" >}}チェックボックスをオンまたはオフにします。
1. {{< ui text="変更を保存" >}}を選択します。

ユーザーのマシンでGitLab Duo CLIの設定を強制するには、[管理対象設定ファイル](settings.md#managed-settings-file)を参照してください。

## GitLab Duo CLIを更新する {#update-the-gitlab-duo-cli}

GitLab Duo CLIを初めてインストールするには、[セットアップ](set_up.md)を参照してください。

GitLab Duo CLIを最新バージョンに手動で更新するには、セットアップに応じたコマンドを実行します:

{{< tabs >}}

{{< tab title="glab" >}}

```shell
glab duo cli --update
```

{{< /tab >}}

{{< tab title="duo" >}}

コンパイル済みバイナリを更新するには、インストールスクリプトを再度実行します。

macOSおよびLinuxの場合:

```shell
bash <(curl --fail --silent --show-error --location "https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/raw/main/packages/cli/app/scripts/install_duo_cli.sh")
```

Windowsの場合:

```shell
irm "https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/raw/main/packages/cli/app/scripts/install_duo_cli.ps1" | iex
```

以前にnpm経由でGitLab Duo CLIをインストールした場合、更新を受け取れなくなります。

CLIの最新バージョンを入手するには、`npm uninstall --global @gitlab/duo-cli`でnpmパッケージをアンインストールしてから、前述のスクリプトを実行してコンパイル済みバイナリをインストールしてください。

{{< /tab >}}

{{< /tabs >}}

## GitLab Duo CLIにコントリビュートする {#contribute-to-the-gitlab-duo-cli}

GitLab Duo CLIへのコントリビュートについては、[開発ガイド](https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/blob/main/packages/cli/app/docs/development.md)を参照してください。

## 関連トピック {#related-topics}

- [GitLab Duo CLIの詳細なリファレンス](https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/blob/main/packages/cli/app/docs/cli-reference.md)
- [エディタ拡張機能のセキュリティに関する考慮事項](../../editor_extensions/security_considerations.md)
- [GitLab CLI](https://docs.gitlab.com/cli/)
- [GitLab Duo Agent Platformをカスタマイズする](../duo_agent_platform/customize/_index.md)
