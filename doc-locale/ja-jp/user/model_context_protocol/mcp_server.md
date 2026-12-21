---
stage: Agent Foundations
group: Agent Execution
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: AIツールをGitLabインスタンスに接続して、GitLab MCPサーバーで利用できるようにします。
title: GitLab MCPサーバー
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: 一般提供

{{< /details >}}

{{< history >}}

- GitLab 18.3で[実験](../../policy/development_stages_support.md#experiment)として、`mcp_server`および`oauth_dynamic_client_registration`という名前の[機能フラグ](../../administration/feature_flags/_index.md)と共に導入されました。デフォルトでは無効になっています。
- 実験からGitLab 18.6で[ベータ](../../policy/development_stages_support.md#beta)に変わりました。機能フラグ[`mcp_server`](https://gitlab.com/gitlab-org/gitlab/-/issues/556448)および[`oauth_dynamic_client_registration`](https://gitlab.com/gitlab-org/gitlab/-/issues/555942)は削除されました。
- `2025-03-26`および`2025-06-18` MCPプロトコル仕様のサポートがGitLab 18.7で[追加](https://gitlab.com/gitlab-org/gitlab/-/issues/581459)されました。
- GitLab 18.7で`2025-11-25` MCPプロトコル仕様のサポートが[追加されました](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/216219)。
- [別々の設定に変更](https://gitlab.com/gitlab-org/gitlab/-/work_items/590729)され、GitLab 19.2でGitLab PremiumからFreeに[移行](https://gitlab.com/groups/gitlab-org/-/work_items/21183)されました。
- GitLab 19.5でツールセットの選択が[追加されました](https://gitlab.com/gitlab-org/gitlab/-/work_items/607755)。
- GitLab 19.5で`duo_agent_platform`ツールセットが[デフォルトで含まれるようになりました](https://gitlab.com/gitlab-org/gitlab/-/work_items/630992)。
- GitLab 19.5で[ベータ](../../policy/development_stages_support.md#beta)から[一般提供](../../policy/development_stages_support.md#generally-available)に変更されました。
- GitLab 19.5で、ユーザーがGitLab Duo Agent Platformを利用できる場合にのみ`duo_agent_platform`ツールセットが[表示されるようになりました](https://gitlab.com/gitlab-org/gitlab/-/work_items/631747)。
- GitLab 19.5で、各ツールの背後にあるライセンス機能がユーザーに利用可能な場合にのみ`code_security`ツールが[表示されるようになりました](https://gitlab.com/gitlab-org/gitlab/-/work_items/629267)。
- GitLab 19.6で`orbit`ツールセットが[追加されました](https://gitlab.com/gitlab-org/orbit/knowledge-graph/-/work_items/1294)。
- GitLab 19.6でGitLab Duoフロー用のサーバー指示が[追加されました](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267999)。

{{< /history >}}

> [!warning]
> この機能に関するフィードバックを提供するには、[イシュー630189](https://gitlab.com/gitlab-org/gitlab/-/issues/630189)にコメントしてください。

GitLab [Model Context Protocol](https://modelcontextprotocol.io/)（MCP）サーバーを使用すると、AIツールとアプリケーションをGitLabインスタンスに安全に接続できます。Claude Desktop、Claude Code、CursorなどのAIアシスタントやその他のMCP互換ツールは、GitLabデータにアクセスし、ユーザーに代わってアクションを実行できます。

GitLab MCPサーバーは、AIツールが以下のことを行うための標準化された方法を提供します:

- GitLabプロジェクト情報にアクセスします。
- イシューとマージリクエストのデータを取得します。
- GitLab APIと安全にやり取りします。
- AIアシスタントを介してGitLab固有の操作を実行します。

GitLab MCPサーバーは、[OAuth 2.0 Dynamic Client Registration](https://tools.ietf.org/html/rfc7591)をサポートしており、AIツールはGitLabインスタンスに自身を登録できます。AIツールが初めてGitLab MCPサーバーに接続すると、次を実行します:

1. OAuthアプリケーションとして自身を登録します。
1. GitLabデータへのアクセス認可をリクエストします。
1. 安全なAPIアクセス用のアクセストークンを受信します。

クリック操作のデモについては、[GitLab Duo Agent Platform - GitLab MCPサーバー](https://gitlab.navattic.com/gitlab-mcp-server)を参照してください。
<!-- Demo published on 2025-09-11 -->

## 前提条件 {#prerequisites}

- MCPサーバーへのアクセスを許可します:
  - GitLab.comでは、[トップレベルグループの場合](../group/access_and_permissions.md#allow-access-to-the-mcp-server)。
  - GitLab Self-ManagedおよびGitLab Dedicatedでは、[インスタンスの場合](../../administration/settings/visibility_and_access_controls.md#allow-access-to-the-mcp-server)。

## 認証 {#authentication}

GitLab MCPサーバーは、次のトークンを受け付けます:

- `mcp`スコープを持つOAuthアクセストークン。MCPクライアントは、接続時に動的クライアント登録または[事前登録済みのOAuthアプリケーション](#reuse-a-single-oauth-application)のいずれかを使用して、OAuthフローを通じてこのトークンを取得します。
- [MCPツールリソースとExecute権限](../../auth/tokens/fine_grained_access_tokens.md)を持つ[きめ細かいパーソナルアクセストークン](../../auth/tokens/fine_grained_access_tokens_rest.md#mcp-tool)。

GitLab MCPサーバーは、スコープが`mcp`または`api`に設定されていても、次のトークンを受け付けません:

- レガシーパーソナルアクセストークン
- プロジェクトアクセストークン
- グループアクセストークン

これらのトークンのいずれかを使用すると、GitLab MCPサーバーは`insufficient_scope`エラーとともに`403 Forbidden`を返します。これらの認証方法のサポートは、[issue 586184](https://gitlab.com/gitlab-org/gitlab/-/work_items/586184)で提案されています。

## GitLab MCPサーバーにクライアントを接続する {#connect-a-client-to-the-gitlab-mcp-server}

GitLab MCPサーバーは2つのトランスポートタイプをサポートしています:

- HTTPトランスポート（推奨）: 追加の依存関係なしでの直接接続。
- `mcp-remote`を使用したstdioトランスポート: プロキシ経由での接続（Node.jsが必要）。

一般的なAIツールは、`mcpServers`キーのJSON設定形式をサポートしており、GitLab MCPサーバーの設定を行うためのさまざまな方法を提供します。

サーバーが返すツールを制限する方法については、[ツールグループ（ツールセット）の選択](#select-tool-groups-toolsets)を参照してください。

### HTTPトランスポート（推奨） {#http-transport-recommended}

{{< history >}}

- GitLab 18.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/577575)されました。
- ツールのプレフィックスがGitLab 18.11で[追加](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/230406)されました。

{{< /history >}}

HTTPトランスポートを使用してGitLab MCPサーバーを設定するには、この形式を使用します:

- `<gitlab.example.com>`を以下に置き換えます:
  - GitLab Self-Managedでは、GitLabインスタンスのURL。
  - GitLab.comでは、`gitlab.com`。

```json
{
  "mcpServers": {
    "GitLab": {
      "type": "http",
      "url": "https://<gitlab.example.com>/api/v4/mcp"
    }
  }
}
```

`X-Gitlab-Mcp-Server-Tool-Name-Prefix` HTTPヘッダーを設定することで、ツール名にプレフィックスを追加できます。プレフィックスを付けることで、他のMCPサーバーや設定内の複数のGitLabインスタンスとのツール名衝突を回避できます。

プレフィックスがこの制限を超えた場合、最初の32文字に切り詰められます。

```json
{
  "mcpServers": {
    "GitLab": {
      "type": "http",
      "url": "https://<gitlab.example.com>/api/v4/mcp",
      "headers": {
        "X-Gitlab-Mcp-Server-Tool-Name-Prefix": "gitlab_"
      }
    }
  }
}
```

### ツールグループ（ツールセット）の選択 {#select-tool-groups-toolsets}

GitLab MCPサーバーが返すツールを特定のグループに制限するには、ツールセット名のカンマ区切りリストを使用して`X-Gitlab-Enabled-Mcp-Server-Toolsets` HTTPヘッダーを設定します。ツールの完全なリストについては、[ツールリファレンス](mcp_server_tools.md)を参照してください。

利用可能なツールセット:

| ツールセット | デフォルトで含まれる |
|---------|----------------------|
| `meta` | 常時 |
| `core` | はい |
| `merge_requests` | はい |
| `work_items` | はい |
| `repository` | はい |
| `ci` | はい |
| `duo_agent_platform` | はい（GitLab Duo Agent Platformが利用可能な場合）|
| `wikis` | いいえ（オプトイン） |
| `code_security` | いいえ（オプトイン） |
| `orbit` | いいえ（オプトイン） |

`duo_agent_platform`ツールは、GitLab Duo Agent Platformがユーザーに利用可能な場合にのみ表示されます。これは、ヘッダーでツールセットをリクエストした場合や、ヘッダーを`all`に設定した場合にも適用されます。

GitLab.comでは、次の両方が真である必要があります:

- GitLab Duo Agent Platformがオンになっているトップレベルグループに、PremiumまたはUltimateプランで所属している、またはGitLabクレジットを通じてGitLab Duo Agent Platformを利用できること。
- GitLab Duo Agent Platformの使用が許可されていること（たとえば、必要なシートを持っていること）。

GitLab Self-ManagedおよびGitLab Dedicatedでは、次のすべてが真である必要があります:

- インスタンスでGitLab Duoが**常にオフ**に設定されていないこと。**デフォルトでオフ**の場合、GitLab Duoをオンにしたグループが使用できるようにツールが表示されます。
- インスタンスにGitLab Duo Agent Platformを含むライセンスがある、またはGitLabクレジットがあること。
- 組織でGitLab Duo Agent Platformがオンになっていること。
- GitLab Duo Agent Platformの使用が許可されていること（たとえば、必要なシートを持っていること）。

詳細については、[GitLab Duo Agent Platformの前提要件](../duo_agent_platform/_index.md#prerequisites)および[GitLab Duo Agent Platformのオンまたはオフの切り替え方法](../duo_agent_platform/turn_on_off.md)を参照してください。

GitLab Duo Agent Platformへのアクセス権がある場合、クライアントが接続すると、GitLab MCPサーバーはサーバー指示も送信します。この指示は、AIツールに対して一致するGitLab Duoフローを提案し、フローを開始する前にユーザーに確認するよう指示します。また、そのフローをすでに実行しているフロートリガーがないことを確認するよう指示します。ヘッダーで`duo_agent_platform`ツールセットが省略されている場合でも、サーバーはこれらの指示を送信します。

`code_security`ツールは、各ツールの背後にある機能がユーザーに利用可能な場合にのみ表示されます。これは、ヘッダーでツールセットをリクエストした場合や、ヘッダーを`all`に設定した場合にも適用されます。

- `list_vulnerabilities`、`get_vulnerability`、`save_vulnerability`にはセキュリティダッシュボードが必要です。
- `attach_scan_profile`にはセキュリティスキャンプロファイルが必要です。

どちらもUltimate機能です。GitLab.comでは、Ultimateトライアルを含むUltimateプランのトップレベルグループに少なくとも1つ所属している場合、ツールが表示されます。そのグループ内のプロジェクトへのアクセスもカウントされます。GitLab Self-ManagedおよびGitLab Dedicatedでは、インスタンスのライセンスにその機能が含まれている場合、ツールが表示されます。

`orbit`ツールセットには、Orbitコマンドごとに1つのツール（たとえば`query_graph`）と、`get_orbit_context`ツールがあります。詳細については、[Orbitツール](mcp_server_tools_orbit.md)を参照してください。Orbitサーバーは、コマンドツールの名前、説明、入力スキーマを設定します。これらのツールは、[Orbitの要件](https://docs.gitlab.com/orbit/)を満たしている場合にのみ表示および実行されます。

Orbitツールは、`orbit`ツールセットをリクエストした場合、またはヘッダーを`all`に設定した場合にのみ表示されます。`X-Gitlab-Enabled-Mcp-Server-Tools`でOrbitツールの名前を指定しても、表示されません。

ツールが表示されても、アクセス権が付与されるわけではありません。各ツールは、呼び出される際にプロジェクトおよびネームスペースの権限を引き続きチェックします。

オプトインのツールセットを含めるには、ヘッダー値に明示的に追加します。すべてのオプトインツールセットを含む、すべてのツールセットをリクエストするには、ヘッダーを`all`に設定します。

両方のヘッダーを省略すると、サーバーはデフォルトのツールセットを返します。ツールセットヘッダーを省略して`X-Gitlab-Enabled-Mcp-Server-Tools`を設定した場合、サーバーはデフォルトのツールセットや`meta`ツールを含まず、指定したツールのみを返します。

`X-Gitlab-Enabled-Mcp-Server-Toolsets`ヘッダー内のツールセット名は大文字小文字を区別せずに照合されるため、`ci`、`CI`、`Ci`はすべて受け付けられます。

ヘッダー内に認識されないツールセット名があると、`400`エラーが返されます。

`X-Gitlab-Enabled-Mcp-Server-Tools`も設定した場合、サーバーは両方のリストの積集合ではなく、和集合を返します。両方のヘッダーを設定しても、いずれか一方のヘッダーだけの場合より少ないツールが返されることはありません。

```json
{
  "mcpServers": {
    "GitLab": {
      "type": "http",
      "url": "https://<gitlab.example.com>/api/v4/mcp",
      "headers": {
        "X-Gitlab-Enabled-Mcp-Server-Toolsets": "core,work_items"
      }
    }
  }
}
```

このヘッダーの設定方法は、クライアントの設定方法によって異なります。このページのクライアントのセクションで、設定形式を確認してください。

- CursorやKiroなど、`headers`キーを受け付けるJSONオブジェクトで設定するクライアント: 前の例を使用します。
- opencodeは、トップレベルの`mcp`キーと`"type": "remote"`を使用するため、[GitLab MCPサーバーへのopencodeの接続](#connect-opencode-to-the-gitlab-mcp-server)のサーバー定義に`headers`キーを追加してください。
- コマンドラインから設定するClaude Code: `--header`を渡します。

  ```shell
  claude mcp add -s user --transport http GitLab https://<gitlab.example.com>/api/v4/mcp \
    --header "X-Gitlab-Enabled-Mcp-Server-Toolsets: core,work_items"
  ```

- Claude DesktopやZedなど、`mcp-remote`を介して接続するクライアント: 引数として`--header`を渡します。

  ```json
  {
    "mcpServers": {
      "GitLab": {
        "command": "npx",
        "args": [
          "-y", "mcp-remote", "https://<gitlab.example.com>/api/v4/mcp",
          "--header", "X-Gitlab-Enabled-Mcp-Server-Toolsets: core,work_items"
        ]
      }
    }
  }
  ```

  Windowsでは、`npx`が呼び出されるとき、`args`内のスペースがエスケープされないため、ヘッダー値が破損します。値を環境変数に設定し、コロンの後のスペースを省略してください:

  ```json
  {
    "mcpServers": {
      "GitLab": {
        "command": "npx",
        "args": [
          "-y", "mcp-remote", "https://<gitlab.example.com>/api/v4/mcp",
          "--header", "X-Gitlab-Enabled-Mcp-Server-Toolsets:${GITLAB_TOOLSETS}"
        ],
        "env": {
          "GITLAB_TOOLSETS": "core,work_items"
        }
      }
    }
  }
  ```

Gemini Code AssistやGemini CLI、VS CodeのGitHub Copilot、OpenAI Codexなど、他のクライアントは独自の設定形式を使用します。カスタムHTTPヘッダーの送信方法については、クライアントのドキュメントを確認してください。

### グループまたはプロジェクトからツールルールを適用する {#apply-tool-rules-from-a-group-or-project}

{{< details >}}

- プラン: Premium、Ultimate

{{< /details >}}

{{< history >}}

- GitLab 19.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/639265)。

{{< /history >}}

[常に拒否の適用](../ai-governance/tool-governance.md#always-deny-enforcement)がオンの場合、ツールリストには拒否されたツールが含まれず、**常に確認**に設定されたツールには注釈が付きます。デフォルトでは、リストはデフォルトのGitLab Duoネームスペースのルールを使用します。

作業しているグループまたはプロジェクトのルールを使用するには、オプションの`X-Gitlab-Namespace-Id` HTTPヘッダーをそのフルパスに設定します。グループIDを使用することもできます。数値はプロジェクトIDではなくネームスペースIDとして読み取られるため、プロジェクトの場合はフルパスを使用してください。グループまたはプロジェクトのルールは、リスト内のデフォルトのGitLab Duoネームスペースのルールを置き換えます。プロジェクトの場合、リストはそのプロジェクトとそのトップレベルグループのルールを使用します。サブグループの場合、リストはそのトップレベルグループのルールを使用します。クライアントは、[ツールグループの選択](#select-tool-groups-toolsets)のヘッダーと同じ方法でこのヘッダーを設定します。

```json
{
  "mcpServers": {
    "GitLab": {
      "type": "http",
      "url": "https://<gitlab.example.com>/api/v4/mcp",
      "headers": {
        "X-Gitlab-Namespace-Id": "my-group/my-project"
      }
    }
  }
}
```

グループまたはプロジェクトが存在しない場合、またはアクセスできない場合、リストはデフォルトのGitLab Duoネームスペースを使用します。

このヘッダーはツールリストのみを変更します。ツールを呼び出すと、サーバーは呼び出しで指定されたプロジェクトまたはグループのルールをチェックします。

### `mcp-remote`を使用したstdioトランスポート {#stdio-transport-with-mcp-remote}

前提条件: 

- Node.jsバージョン20以降をインストールします。

stdioトランスポートを使用してGitLab MCPサーバーを設定するには、この形式を使用します:

- `"command":`パラメータの場合、`npx`がグローバルではなくローカルにインストールされている場合は、`npx`へのフルパスを指定してください。
- `<gitlab.example.com>`を以下に置き換えます:
  - GitLab Self-Managedでは、GitLabインスタンスのURL。
  - GitLab.comでは、`gitlab.com`。

```json
{
  "mcpServers": {
    "GitLab": {
      "command": "npx",
      "args": [
        "mcp-remote",
        "https://<gitlab.example.com>/api/v4/mcp"
      ]
    }
  }
}
```

## CursorをGitLab MCPサーバーに接続する {#connect-cursor-to-the-gitlab-mcp-server}

Cursorは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。CursorでGitLab MCPサーバーを設定するには:

1. Cursorで、**設定** > **Cursor Settings** > **Tools & MCP**に移動します。
1. **Installed MCP Servers**の下で、**New MCP Server**を選択します。
1. 開いた`mcp.json`ファイル内の`mcpServers`キーに、この定義を追加します:
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```json
   {
     "mcpServers": {
       "GitLab": {
          "type": "http",
          "url": "https://<gitlab.example.com>/api/v4/mcp"
       }
     }
   }
   ```

1. ファイルを保存し、ブラウザでOAuth認可ページが開くのを待ちます。

   ページが開かない場合は、Cursorを閉じて再起動します。
1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## Amazon Q DeveloperをGitLab MCPサーバーに接続する {#connect-amazon-q-developer-to-the-gitlab-mcp-server}

Amazon Q Developerは、`mcp-remote`プロキシを介してstdioトランスポートを使用します。サーバーは、JSONファイルではなくフォームで設定します。

前提条件: 

- Node.jsバージョン20以降をインストールします。

Amazon Q DeveloperでGitLab MCPサーバーを設定するには:

1. Amazon Qパネルで、MCPサーバー設定に移動し、サーバーを追加します。
1. フォームに入力します:
   - **スコープ**には、サーバーをどこでも使用する場合は**グローバル**を選択し、1つのワークスペースに限定する場合は**This workspace**を選択します。
   - **名前**には、`gitlab`と入力します。
   - **トランスポート**には、`stdio`を選択します。
   - **コマンド**には、`npx`と入力します。`npx`がグローバルではなくローカルにインストールされている場合は、`npx`のフルパスを指定してください。
   - **引数**には、`-y`、`mcp-remote`、`https://<gitlab.example.com>/api/v4/mcp`の3つの別々の引数を追加します。`<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。
   - **タイムアウト**には、`60`と入力します。
1. 設定を保存します。
1. ブラウザで、認可リクエストを確認して承認します。

`mcp-remote`を特定のバージョンに固定しないでください。固定は、OAuthスコープのリクエスト方法に対する回避策であり、サーバーは現在、動的クライアント登録時にそのスコープをデフォルトで設定します。固定されたプロキシは、アップストリームの修正も見逃します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## Claude CodeをGitLab MCPサーバーに接続する {#connect-claude-code-to-the-gitlab-mcp-server}

Claude Codeは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。Claude CodeでGitLab MCPサーバーを設定するには:

1. ターミナルで、CLIを使用してGitLab MCPサーバーを追加します:
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```shell
   claude mcp add -s user --transport http GitLab https://<gitlab.example.com>/api/v4/mcp
   ```

   `-s user`スコープにより、サーバーはすべてのプロジェクトで利用可能になります。これを指定しない場合、サーバーは`local`スコープで追加され、コマンドを実行したディレクトリでのみ利用可能になります。

   すでにGitLab MCPサーバーを設定している場合、`claude mcp add`はそれを上書きしません。既存のサーバーを一覧表示し、GitLabエントリがどのスコープを使用しているかを確認します:

   ```shell
   claude mcp list
   ```

   そのスコープの既存のエントリを削除してから、再度追加します。これらの手順の以前のバージョンに従って追加されたエントリは、`-s`フラグが指定されていなかったため、`local`スコープになっています。同じ名前の`user`エントリよりも`local`エントリが優先されます。

   ```shell
   claude mcp remove GitLab -s local
   ```

1. Claude Codeを起動します:

   ```shell
   claude
   ```

1. GitLab MCPサーバーで認証します:
   - チャットで、`/mcp`と入力します。
   - リストからGitLabサーバーを選択します。
   - ブラウザで、認可リクエストを確認して承認します。

1. オプション。接続を確認するには、もう一度`/mcp`と入力します。お使いのGitLabサーバーが接続済みとして表示されるはずです。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## Claude DesktopをGitLab MCPサーバーに接続する {#connect-claude-desktop-to-the-gitlab-mcp-server}

前提条件: 

- Node.jsバージョン20以降をインストールします。
- Node.jsが`PATH`環境変数（`which -a node`）でグローバルに利用できる状態であること。

Claude DesktopでGitLab MCPサーバーを設定するには:

1. Claude Desktopを開きます。
1. 設定ファイルを編集します。次のいずれかを実行します:
   - Claude Desktopで、**Settings** > **Developer** > **Edit Config**に移動します。
   - macOSで、`~/Library/Application Support/Claude/claude_desktop_config.json`ファイルを開きます。
1. GitLab MCPサーバーのこのエントリを、必要に応じて編集して追加します:
   - `"command":`パラメータの場合、`npx`がグローバルではなくローカルにインストールされている場合は、`npx`へのフルパスを指定してください。
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`GitLab.com`。

   ```json
   {
     "mcpServers": {
       "GitLab": {
         "command": "npx",
         "args": [
           "-y",
           "mcp-remote",
           "https://<gitlab.example.com>/api/v4/mcp"
         ]
       }
     }
   }
   ```

1. 設定を保存して、Claude Desktopを再起動します。
1. 最初の接続時に、Claude DesktopはOAuthのブラウザウィンドウを開きます。リクエストを確認して承認します。
1. **Settings** > **Developer**に移動し、新しいGitLab MCP設定を確認します。
1. **設定** > **Connectors**に移動し、接続されているGitLab MCPサーバーを調べます。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## Claude組織をGitLab MCPサーバーに接続する {#connect-a-claude-organization-to-the-gitlab-mcp-server}

Claude TeamまたはClaude Enterprise組織のオーナーである場合、組織のカスタムコネクタとしてGitLab MCPサーバーを追加できます。その後、メンバーは設定ファイルを編集することなく、ClaudeからGitLabに接続できます。

コネクタを追加すると、GitLab MCPサーバーは、Claude DesktopおよびWeb版Claudeで、Claude組織のメンバーがすぐに利用できるようになります。コネクタは、メンバーを自動的に接続するわけではありません。各メンバーは一度GitLabにサインインし、自身の権限に限定された独自のトークンを取得します。

コネクタはClaude Codeの中央設定ではありません。Claudeアカウントを使用してClaude Codeにサインインするメンバーは、Claudeでコネクタを接続した後にそれを使用できます。APIキーなど、別の方法でClaude Codeにサインインするメンバーは、自分で[Claude CodeをGitLab MCPサーバーに接続する](#connect-claude-code-to-the-gitlab-mcp-server)必要があります。

前提条件: 

- Claude組織のオーナーロール。
- MCPサーバーへのアクセスが許可されている必要があります。詳細については、[前提要件](#prerequisites)を参照してください。
- グループ所有のOAuthアプリケーションを作成する場合は、GitLabグループのオーナーロール。
- GitLab Self-ManagedおよびGitLab Dedicatedでは、インスタンスがインターネットから到達可能であるか、AnthropicのIPアドレスを許可している必要があります。ClaudeはAnthropicクラウドからGitLab MCPサーバーに接続します。インスタンスに到達できない場合、各ユーザーがGitLab MCPサーバーをローカルに設定する必要があります。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

Claude組織をGitLab MCPサーバーに接続するには:

1. 次のいずれかに該当する場合は、グループ所有のOAuthアプリケーションを作成します:
   - 管理者が[OAuth動的クライアント登録をオフにしている](../../administration/settings/account_and_limit_settings.md#turn-off-oauth-dynamic-client-registration)。この場合、アプリケーションが必要です。
   - 多くのメンバーがIPアドレスを共有しており、登録のレート制限を超える可能性があります。

   それ以外の場合は、この手順をスキップします。詳細については、[単一のOAuthアプリケーションの再利用](#reuse-a-single-oauth-application)を参照してください。アプリケーションを作成するには:
   1. 上部のバーで{{< ui text="検索または移動先" >}}を選択し、グループを見つけます。
   1. 左側のサイドバーで、{{< ui text="設定" >}} > {{< ui text="アプリケーション" >}}を選択します。
   1. 次の値でアプリケーションを作成します:
      - 名前: アプリケーションの名前（たとえば`Claude`）。
      - リダイレクトURI: `https://claude.ai/api/mcp/auth_callback`
      - スコープ: **mcp**を選択します。
      - {{< ui text="非公開" >}}: 非公開でないアプリケーションの場合はチェックボックスをクリアし、非公開アプリケーションの場合は選択したままにします。
   1. アプリケーションを保存し、アプリケーションIDをコピーします。非公開アプリケーションの場合は、シークレットもコピーします。
1. Claudeで、カスタムコネクタを追加します:
   1. {{< external-ui text="Organization settings" >}} > {{< external-ui text="Connectors" >}}に移動します。
   1. {{< external-ui text="Add" >}} > {{< external-ui text="Custom" >}} > {{< external-ui text="Web" >}}を選択します。
   1. 名前には`GitLab`と入力します。
   1. URLには`https://<gitlab.example.com>/api/v4/mcp`と入力します。`<gitlab.example.com>`を以下に置き換えます:
      - GitLab.comでは、`gitlab.com`。
      - GitLab Self-ManagedおよびGitLab Dedicatedでは、GitLabインスタンスのURL。
   1. OAuthアプリケーションを作成した場合は、詳細設定を展開し、アプリケーションIDをOAuthクライアントIDとして入力します。非公開アプリケーションの場合は、シークレットをOAuthクライアントシークレットとして入力します。非公開でないアプリケーションの場合は、クライアントシークレットを空欄のままにします。
1. Claude組織の各メンバーにGitLabへの接続を依頼します。Claudeで、各メンバーは{{< external-ui text="Customize" >}} > {{< external-ui text="Connectors" >}} > {{< external-ui text="GitLab" >}}に移動し、{{< external-ui text="Connect" >}}を選択して、GitLabにサインインします。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

## Gemini Code AssistとGemini CLIをGitLab MCPサーバーに接続する {#connect-gemini-code-assist-and-gemini-cli-to-the-gitlab-mcp-server}

Gemini Code AssistとGemini CLIは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。Gemini Code AssistまたはGemini CLIでGitLab MCPサーバーを設定するには:

1. `~/.gemini/settings.json`を編集し、GitLab MCPサーバーを追加します。
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```json
   {
     "mcpServers": {
       "GitLab": {
         "httpUrl": "https://<gitlab.example.com>/api/v4/mcp"
       }
     }
   }
   ```

1. Gemini Code AssistまたはGemini CLIで、`/mcp auth GitLab`コマンドを実行します。

   OAuth認可ページが表示されるはずです。そうでない場合は、Gemini Code AssistまたはGemini CLIを再起動してください。

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## VS CodeのGitHub CopilotをGitLab MCPサーバーに接続する {#connect-github-copilot-in-vs-code-to-the-gitlab-mcp-server}

GitHub Copilotは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。VS CodeのGitHub CopilotでGitLab MCPサーバーを設定するには:

1. VS Codeでコマンドパレットを開きます。
   - macOSで、<kbd>Command</kbd>+<kbd>Shift</kbd>+<kbd>P</kbd>を押します。
   - WindowsまたはLinuxで、<kbd>Control</kbd>+<kbd>Shift</kbd>+<kbd>P</kbd>を押します。
1. `MCP: Add Server`と入力して<kbd>Enter</kbd>キーを押します。
1. サーバータイプには、**HTTP**を選択します。
1. サーバーURLには、`https://<gitlab.example.com>/api/v4/mcp`と入力します。
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。
1. サーバーIDには、`GitLab`と入力します。
1. 設定をグローバルに、または`vscode/mcp.json`ワークスペースに保存します。

   OAuth認可ページが表示されるはずです。そうでない場合は、コマンドパレットを開いて**MCP: List Servers**を検索してステータスを確認するか、サーバーを再起動してください。

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## Kiro IDEおよびCLIをGitLab MCPサーバーに接続する {#connect-kiro-ide-and-cli-to-the-gitlab-mcp-server}

Kiro IDEおよびCLIは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。Kiro IDEまたはCLIでGitLab MCPサーバーを設定するには:

1. `~/.kiro/settings/mcp.json`を編集し、GitLab MCPサーバーを追加します。
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```json
   {
     "mcpServers": {
       "GitLab": {
         "type": "http",
         "url": "https://<gitlab.example.com>/api/v4/mcp"
       }
     }
   }
   ```

1. 設定を保存します。

   OAuth認可ページが表示されるはずです。そうでない場合は、Kiro CLIを開いて`/mcp`コマンドを実行してください。

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## OpenCodeをGitLab MCPサーバーに接続する {#connect-opencode-to-the-gitlab-mcp-server}

OpenCodeは、追加の依存関係なしで直接接続するためにHTTPトランスポートを使用します。OpenCodeでGitLab MCPサーバーを設定するには:

1. `~/.config/opencode/opencode.json`ファイル内の`mcp`キーに、この定義を追加します:
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```json
   {
     "mcp": {
       "gitlab-mcp": {
         "type": "remote",
         "url": "https://<gitlab.example.com>/api/v4/mcp",
         "enabled": true
       }
     }
   }
   ```

1. ファイルを保存します。
1. GitLab MCPサーバーで認証します:

   ```shell
   opencode mcp auth gitlab-mcp
   ```

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## OpenAI CodexをGitLab MCPサーバーに接続する {#connect-openai-codex-to-the-gitlab-mcp-server}

OpenAI Codexは、追加の依存関係なしに直接接続するためにHTTPトランスポートを使用します。OpenAI CodexでGitLab MCPサーバーを設定するには:

1. ターミナルで、CLIを使用してGitLab MCPサーバーを追加します:
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```shell
   codex mcp add GitLab --url "https://<gitlab.example.com>/api/v4/mcp"
   ```

1. オプション。`codex mcp add`によってGitLab MCPサーバーが`~/.codex/config.toml`に追加されたことを確認します:

   ```toml
   [mcp_servers.GitLab]
   url = "https://<gitlab.example.com>/api/v4/mcp"
   ```

   ファイルに複数の`[mcp_servers.GitLab]`テーブルがある場合は、余分なものを削除します。Codexは、重複するテーブルを持つ`config.toml`ファイルを読み込めません。

1. ログインフローを実行し、GitLabインスタンスで認証します。

   ```shell
   codex mcp login GitLab
   ```

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## ZedをGitLab MCPサーバーに接続する {#connect-zed-to-the-gitlab-mcp-server}

前提条件: 

- Node.jsバージョン20以降をインストールします。
- Node.jsが`PATH`環境変数（`which -a node`）でグローバルに利用できる状態であること。

ZedでGitLab MCPサーバーを設定するには:

1. Zedで、コマンドパレットを開きます:
   - macOSで、<kbd>Command</kbd>+<kbd>Shift</kbd>+<kbd>P</kbd>を押します。
   - WindowsまたはLinuxで、<kbd>Control</kbd>+<kbd>Shift</kbd>+<kbd>P</kbd>を押します。
1. `agent: open settings`と入力して<kbd>Enter</kbd>キーを押します。
1. **Model Context Protocol（MCP）Servers**セクションで、**Add Server**を選択します。
1. `args`のサーバーURLには、`https://<gitlab.example.com>/api/v4/mcp`を使用します。
   - `<gitlab.example.com>`を以下に置き換えます:
     - GitLab Self-Managedでは、GitLabインスタンスのURL。
     - GitLab.comでは、`gitlab.com`。

   ```json
   {
     /// The name of your MCP server
     "GitLab": {
       /// The command which runs the MCP server
       "command": "npx",
       /// The arguments to pass to the MCP server
       "args": ["-y","mcp-remote@latest","https://<gitlab.example.com>/api/v4/mcp"],
       /// The environment variables to set
       "env": {}
     }
   }
   ```

1. 設定を保存します。

   OAuth認可ページが表示されるはずです。表示されない場合は、**GitLab**切替をオフにしてからもう一度オンにします。

1. ブラウザで、認可リクエストを確認して承認します。

これで、新しいチャットを開始し、[利用可能なツール](mcp_server_tools.md)に応じて質問できます。

> [!warning]
> これらのツールを使用する際は、プロンプトインジェクションから保護する責任があります。最大限の注意を払うか、信頼できるGitLabオブジェクトでのみMCPツールを使用してください。

## 単一のOAuthアプリケーションを再利用する {#reuse-a-single-oauth-application}

{{< history >}}

- OAuthアプリケーションの作成は、管理者UIを通じて[GitLab](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/245979) 19.3で導入されました。
- OAuthアプリケーションの作成は、グループおよびユーザーUIを通じて[GitLab](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/247698) 19.3で導入されました。

{{< /history >}}

MCPクライアントがGitLab MCPサーバーに接続すると、OAuth 2.0 Dynamic Client Registration（DCR）を使用して、GitLabインスタンスに新しいOAuthアプリケーションを作成します。

単一の事前登録済みOAuthアプリケーションを再利用する必要があるかどうかは、インスタンスによって異なります:

- 管理者がDCRをオフにしているインスタンスでは、MCPクライアントがアプリケーションを自動的に登録できないため、事前登録済みのOAuthアプリケーションを再利用する必要があります。詳細については、[OAuth動的クライアント登録をオフにする](../../administration/settings/account_and_limit_settings.md#turn-off-oauth-dynamic-client-registration)を参照してください。
- 他のすべてのインスタンスでは、事前登録済みのOAuthアプリケーションを再利用することはオプションです。DCRに関する以下の問題を回避するために、再利用してください:
  - GitLab Self-ManagedおよびGitLab Dedicatedでは、多数のユーザー、または繰り返し接続するクライアントが、インスタンス上に大量のOAuthアプリケーションを作成する可能性があります。
  - IPアドレスは、DCRのリクエストを1時間あたり10件の登録にレート制限します。企業のネットワークやVPNなど、エグレスIPアドレスを共有しているユーザーは、この制限を超過し、MCPサーバーへの認証に失敗する可能性があります。

すべてのユーザーはOAuthで引き続き認証を行い、独自のアクセストークンを受け取ります。共有アプリケーションはOAuthクライアントIDであり、共有クレデンシャルではありません。

再利用するユーザーに応じて、以下のスコープのいずれかでOAuthアプリケーションを作成します:

- インスタンス: インスタンス上のすべてのユーザーが共有します。
- グループ: グループのメンバーが共有します。
- ユーザー: ユーザー自身のアカウント用です。

前提条件: 

- 以下をサポートするMCPクライアント:
  - 事前設定済みのOAuth認証情報
  - 設定内の`clientId`フィールド
- インスタンス用にアプリケーションを作成する場合、管理者アクセス権限が必要です。
- グループ用にアプリケーションを作成する場合、そのグループのオーナーロールが必要です。

OAuthアプリケーションを作成するには:

1. [インスタンス](../../integration/oauth_provider.md#create-an-instance-wide-application)、[グループ](../../integration/oauth_provider.md#create-a-group-owned-application)、または[ユーザー](../../integration/oauth_provider.md#create-a-user-owned-application)用にOAuthアプリケーションを作成します。
1. スコープでは、**mcp**を選択し、**非公開**チェックボックスをオフにします。
1. アプリケーションを保存します。
1. アプリケーションIDを使用してMCPクライアントを設定するか、アプリケーションを再利用するユーザーにアプリケーションIDを提供します。アプリケーションIDは`clientId`です。設定キーはクライアントによって異なりますが、通常、GitLab MCPサーバーのOAuth設定では`clientId`または`client_id`と名付けられ、ほとんどの場合`mcp.json`ファイルにあります。

インスタンスおよびユーザーアプリケーションの場合、[REST API](../../api/applications.md#create-an-application)を使用してアプリケーションを作成することもできます。グループ所有のアプリケーションにはREST APIが存在しないため、グループUIを使用する必要があります。

> [!note]
> OAuthアプリケーションに登録されたリダイレクトURIは、MCPクライアントがOAuthフロー中に送信するリダイレクトURIと完全に一致する必要があります。クライアントのドキュメントで、使用するリダイレクトURIを確認してください。単一の共有OAuthアプリケーションは、異なるリダイレクトURIを使用するMCPクライアントにサービスを提供できません。ユーザーが異なるリダイレクトURIを使用するMCPクライアントを使用している場合は、クライアントタイプごとに個別の共有OAuthアプリケーションを作成してください。

### セキュリティに関する考慮事項 {#security-considerations}

クライアントIDで認証するユーザーは、引き続き独自のGitLab認証情報でOAuth認可を完了する必要があります。彼らは許可されたデータのみにアクセスできます。

GitLabは、どのMCPクライアントアプリケーションが`clientId`を提示するかを検証しません。特定のMCPクライアント用にOAuthアプリケーションを作成した場合、事前登録をサポートする他のどのMCPクライアントも同じ`clientId`を使用して認証できます。`clientId`は、どのOAuthアプリケーションが使用されるかを制御し、どのクライアントソフトウェアが許可されるかを制御するものではありません。

REST APIで作成された事前登録済みアプリケーションは、証明キーfor Code Exchange（PKCE）を強制しません。PKCEは、パブリッククライアントに対する認可コードの傍受を防ぎます。

PKCEを強制するには、MCPクライアントがOAuthフロー中に`code_challenge`と`code_challenge_method`パラメータを送信することを確認してください。GitLabは事前登録済みアプリケーションのPKCEパラメータを受け入れますが、必須ではありません。

## レート制限 {#rate-limits}

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com

{{< /details >}}

{{< history >}}

- GitLab 19.5で、`rate_limiter_mcp_limits_free_info`、`rate_limiter_mcp_limits_free_enforce`、`rate_limiter_mcp_limits_premium_info`、`rate_limiter_mcp_limits_premium_enforce`、`rate_limiter_mcp_limits_ultimate_info`、`rate_limiter_mcp_limits_ultimate_enforce`という名前の[機能フラグ付きで](../../administration/feature_flags/_index.md) [導入されました](https://gitlab.com/gitlab-org/gitlab/-/issues/629883)。デフォルトでは無効になっています。
- GitLab 19.6で、`rate_limiter_mcp_sustained_limits_free_info`、`rate_limiter_mcp_sustained_limits_free_enforce`、`rate_limiter_mcp_sustained_limits_premium_info`、`rate_limiter_mcp_sustained_limits_premium_enforce`、`rate_limiter_mcp_sustained_limits_ultimate_info`、`rate_limiter_mcp_sustained_limits_ultimate_enforce`という名前の[機能フラグ付きで](../../administration/feature_flags/_index.md)、1時間あたりの制限が[導入されました](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264022)。デフォルトでは無効になっています。
- GitLab 19.6で、1分あたりの制限が[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/633216)になりました。機能フラグ`rate_limiter_mcp_limits_free_info`、`rate_limiter_mcp_limits_free_enforce`、`rate_limiter_mcp_limits_premium_info`、`rate_limiter_mcp_limits_premium_enforce`、`rate_limiter_mcp_limits_ultimate_info`、`rate_limiter_mcp_limits_ultimate_enforce`は削除されました。

{{< /history >}}

> [!flag]
> 1時間あたりの制限の可用性は機能フラグによって制御されます。詳細については、履歴を参照してください。

MCPサーバーエンドポイント`POST /api/v4/mcp`へのリクエストは、ユーザーごとにそのネームスペースのプランによって制限されます:

| プラン     | 1分あたりの制限 | 1時間あたりの制限 |
| -------- | ----------------- | --------------- |
| Free     | 60                | 3,600           |
| Premium  | 600               | 5,000           |
| Ultimate | 600               | 5,000           |

これらの制限は、クライアントやトークンごとではなく、ユーザーごとに適用されます。複数のMCPクライアントを接続するユーザーは、それらすべてで1つの許容量を共有します。

MCPサーバーのリクエストは、すべてのトラフィックに適用される[GitLab.comのレート制限](../gitlab_com/rate_limits.md)にもカウントされるため、リクエストはどちらの制限にも達する可能性があります。MCPサーバーの制限は、すべてのプランにおいて、両者のうち低い方になります。

制限を超えると、GitLabは`Retry-After`や`RateLimit-Reset`を含む[標準のレート制限ヘッダー](../../administration/settings/user_and_ip_rate_limits.md#response-headers)とともに`429 Too Many Requests`を返します。`RateLimit-Name`は、到達した制限を識別します。

1分あたりの制限によって拒否されたリクエストは、それでも1時間あたりの制限にカウントされます。クライアントが`429`応答の後に待機せずに再試行すると、クライアントは1時間あたりの制限に達する可能性があり、GitLabはその制限がリセットされるまでリクエストを拒否します。

ツールの背後にあるGitLab APIエンドポイントのレート制限は、別の方法で報告されます。その場合については、[`rate_limited`ツールの結果](mcp_server_troubleshooting.md#error-rate_limited-tool-result)を参照してください。

GitLab Self-ManagedおよびGitLab Dedicatedでは、管理者がインスタンスに対して単一のMCPサーバー制限を設定します。詳細については、[認証済みMCPサーバーリクエストのレート制限](../../administration/settings/user_and_ip_rate_limits.md#enable-authenticated-mcp-server-request-rate-limit)を参照してください。

### セキュリティツールの制限 {#security-tool-limits}

{{< details >}}

- プラン: Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 19.7で`mcp_security_rate_limits`という名前の[機能フラグを使用して](../../administration/feature_flags/_index.md) [導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267785)されました。デフォルトでは無効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

[`code_security`](mcp_server_tools.md#tools-by-toolset)ツールセットのツールの呼び出しは、ユーザーごとに制限されます:

| ツール                                          | 1分あたりの制限 |
| ---------------------------------------------- | ----------------- |
| `list_vulnerabilities`および`get_vulnerability` | 60                |
| `save_vulnerability`および`attach_scan_profile` | 20                |

各制限は、すべてのプロジェクトおよびグループにわたってユーザーごとに1つの許容量です。たとえば、2つの異なるプロジェクトに対する`list_vulnerabilities`の呼び出しは、同じ制限にカウントされます。`dismiss_vulnerability`などのエイリアスを介した`save_vulnerability`の呼び出しは、`save_vulnerability`の制限にカウントされます。

これらの制限は、MCPサーバーの制限に加えて適用され、設定することはできません。制限を超えると、ツールはHTTPの`429`応答ではなく、`rate_limited`ツールの結果を返します。結果には、到達した制限（`mcp_security_read`または`mcp_security_write`）の名前が示されます。

[スロットルユーザー許可リスト](../../administration/settings/user_and_ip_rate_limits.md#allow-specific-users-to-bypass-authenticated-request-rate-limiting)内のユーザーは制限されません。

## サポートされているMCPプロトコルバージョン {#supported-mcp-protocol-versions}

GitLab MCPサーバーは、`initialize`リクエストでプロトコルバージョンをネゴシエートします。クライアントがサーバーがサポートしていないバージョンをリクエストすると、サーバーはサポートされているバージョンをリストしたJSON-RPCエラーを返します。

| プロトコルバージョン | サポート |
|------------------|---------|
| `2025-11-25`     | サポートされています。サーバーは、クライアントが新しいバージョンを要求した場合にも、このバージョンで応答します。 |
| `2025-06-18`     | サポートされています。 |
| `2025-03-26`     | サポートされています。 |
| `2026-07-28`     | `initialize`リクエストでのみ受け付けられます。このバージョンのステートレス機能をまだ実装していないため、サーバーは`2025-11-25`で応答します。進捗状況については、[issue 627825](https://gitlab.com/gitlab-org/gitlab/-/work_items/627825)を参照してください。 |

GitLabは、MCP仕様がプロトコルバージョンを非推奨にした後も、そのバージョンのサポートを継続します。プロトコルバージョンの削除は破壊的変更です。GitLabは、バージョンが削除される前に、[非推奨と削除](../../update/deprecations.md)ページでその削除を発表します。

## 監査イベント {#audit-events}

GitLabは、クライアントがGitLab MCPサーバーに対して行う各ツール呼び出しについて、AI監査イベントを記録できます。詳細については、[GitLab MCPサーバーの監査イベント](../ai-governance/ai-audit-events.md#audit-events-for-the-gitlab-mcp-server)を参照してください。

## 関連トピック {#related-topics}

- [AIカタログ内のMCPサーバー](../gitlab_duo/model_context_protocol/ai_catalog_mcp_servers.md)
