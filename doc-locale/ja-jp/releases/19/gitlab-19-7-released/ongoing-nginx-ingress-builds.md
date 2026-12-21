---
title: NGINX Ingressビルドの継続対応
stage: gitlab_delivery
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "https://docs.gitlab.com/charts/charts/nginx/#controller-image"
work_item: "https://gitlab.com/gitlab-org/charts/gitlab/-/merge_requests/5657"
categories: [ Cloud Native Installation ]
weight: 30
---

アップストリームのNGINX Ingressプロジェクトは廃止され、セキュリティ修正の提供が終了しました。
GitLab Helmチャート10.7.0では、バンドルされているNGINX Ingressが、GitLabが
[Chainguardフォーク](https://github.com/chainguard-forks/ingress-nginx)からビルドしたコントローラーイメージを使用するようになりました。このフォークでは引き続き修正が提供されています。
チャート10.4.13、10.5.11、および10.6.3もこのイメージを使用しています。
UBIおよびFIPSイメージは、NGINX 1.25.5からNGINX 1.27.1にアップグレードされます。
Envoy Gatewayまたは外部コントローラーを使用しているインスタンスは影響を受けません。

GitLabは、GitLab 20.0に予定されている、バンドルされたNGINX Ingressの削除まで、このイメージを提供します。
それまでに、
[バンドルされているEnvoy Gateway](https://docs.gitlab.com/charts/installation/migration/envoy_gateway_migration/)、
[外部Gateway APIプロバイダー](https://docs.gitlab.com/charts/advanced/gateway-api/#using-an-external-gateway-api-provider)、
または[外部Ingressコントローラー](https://docs.gitlab.com/charts/advanced/external-ingress/)への移行を行ってください。
詳細については、[NGINX Ingress](../../../update/deprecations.md#support-for-nginx-ingress)および
[バンドルされているIngressコントローラーチャート](../../../update/deprecations.md#support-for-nginx-ingress-haproxy-and-traefik-charts)の非推奨情報を参照してください。
