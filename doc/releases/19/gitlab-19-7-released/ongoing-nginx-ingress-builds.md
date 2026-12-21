---
title: Ongoing NGINX Ingress builds
stage: gitlab_delivery
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "https://docs.gitlab.com/charts/charts/nginx/#controller-image"
work_item: "https://gitlab.com/gitlab-org/charts/gitlab/-/merge_requests/5657"
categories: [ Cloud Native Installation ]
weight: 30
---

The upstream NGINX Ingress project is retired and no longer receives security fixes.
In GitLab Helm chart 10.7.0, the bundled NGINX Ingress uses a controller image that GitLab builds
from the [Chainguard fork](https://github.com/chainguard-forks/ingress-nginx), which still receives fixes.
Chart 10.4.13, 10.5.11, and 10.6.3 also use this image.
The UBI and FIPS images upgrade from NGINX 1.25.5 to NGINX 1.27.1.
Instances that use Envoy Gateway or an external controller are not affected.

GitLab provides this image until the planned removal of the bundled NGINX Ingress in GitLab 20.0.
Before then, migrate to the
[bundled Envoy Gateway](https://docs.gitlab.com/charts/installation/migration/envoy_gateway_migration/),
an [external Gateway API provider](https://docs.gitlab.com/charts/advanced/gateway-api/#using-an-external-gateway-api-provider),
or an [external Ingress controller](https://docs.gitlab.com/charts/advanced/external-ingress/).
For more information, see the deprecations for
[NGINX Ingress](../../../update/deprecations.md#support-for-nginx-ingress) and the
[bundled Ingress controller charts](../../../update/deprecations.md#support-for-nginx-ingress-haproxy-and-traefik-charts).
