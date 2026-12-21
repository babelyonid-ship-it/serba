---
stage: GitLab Dedicated
group: Geo
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: Geo SSHレスポンスコードエラーのトラブルシューティング
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

## NGINX Ingressを使用するクラウドネイティブデプロイでSSHによるプルとプッシュが無期限にハングする {#ssh-pull-and-push-hang-indefinitely-on-cloud-native-deployments-using-nginx-ingress}

> [!note]
> この問題は、バンドルされているNGINX Ingressを使用するクラウドネイティブGitLabデプロイにのみ影響します。IngressコントローラーとしてEnvoyを使用するデプロイは、この問題の影響を受けません。

Helmチャートを使用してデプロイされたセカンダリサイトでは、次の機能フラグが有効になっている場合、SSHによるプッシュとプルが無期限にハングすることがあります。

- `geo_proxy_fetch_ssh_to_primary`
- `geo_proxy_push_ssh_to_primary`

これらのフラグは、Geoセカンダリに対して開始されたGit操作のSSHプロキシパスを変更します。GitLab 19.4.0以降では、これらのフラグがデフォルトで有効になっています。

この問題は、WebserviceのIngressにおけるNGINXのリクエストバッファリングが原因で発生します。Gitクライアントがrefの通知を待機している間、GitLab Shellはストリーミング形式のリクエスト本文を送信します。NGINXはリクエスト本文を待機し、Gitクライアントはレスポンスを待機するため、リクエストがWorkhorseに到達しません。

この問題を修正するには、デプロイ環境に応じて、次のいずれかの方法を選択してください:

- GitLab 18.11以前の場合: 次の両方の機能フラグを無効にします:
  - `geo_proxy_fetch_ssh_to_primary`
  - `geo_proxy_push_ssh_to_primary`
- GitLab 19.0以降の場合:
  - Ingressコントローラーとして[Envoy Gateway](https://docs.gitlab.com/charts/installation/migration/envoy_gateway_migration/)を使用するようにアップグレードします。

バンドルされているNGINX Ingressを使用する場合は、両方の機能フラグを有効にしたままにしないでください。有効にしたままにすると、ユーザーがGeoセカンダリ経由でSSHフェッチやプッシュを完了できなくなる可能性があります。
<!-- vale gitlab_docs.Capitalization = NO -->
技術的な詳細については、[Geo proxied git fetch error: fatal: the remote end hung up unexpectedly](https://gitlab.com/gitlab-org/gitlab/-/work_items/454707)を参照してください。
<!-- vale gitlab_docs.Capitalization = YES -->
## エラー: GeoセカンダリでSSH経由でプッシュすると`Net::ReadTimeout`が発生する {#error-netreadtimeout-when-pushing-through-ssh-on-a-geo-secondary}

GeoセカンダリサイトでSSH経由で大規模なリポジトリをプッシュすると、タイムアウトが発生する場合があります。これは、Railsがプッシュをプライマリにプロキシし、デフォルトのタイムアウトが60秒に設定されているためです。[このGeoイシューで説明されています](https://gitlab.com/gitlab-org/gitlab/-/issues/7405)。この問題は、`geo_proxy_push_ssh_to_primary`機能フラグが無効になっている場合にのみ発生します。

現在、次の回避策があります:

- 代わりにHTTP経由でプッシュします。この場合、Workhorseがリクエストをプライマリにプロキシします（Geoプロキシが有効になっていない場合は、プライマリにリダイレクトします）。
- プライマリに直接プッシュします。

ログの例（`gitlab-shell.log`）:

```plaintext
Failed to contact primary https://primary.domain.com/namespace/push_test.git\\nError: Net::ReadTimeout\",\"result\":null}" code=500 method=POST pid=5483 url="http://127.0.0.1:3000/api/v4/geo/proxy_git_push_ssh/push"
```
