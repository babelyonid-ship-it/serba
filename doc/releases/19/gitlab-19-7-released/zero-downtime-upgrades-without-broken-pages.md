---
title: Zero-downtime upgrades without broken pages
stage: gitlab_delivery
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "https://docs.gitlab.com/charts/installation/upgrade/#serve-assets-of-both-versions"
work_item: "https://gitlab.com/groups/gitlab-com/gl-infra/software-delivery/operate/-/work_items/24"
categories: [ Cloud Native Installation ]
weight: 50
---

During a zero-downtime upgrade, Pods of both GitLab versions run at the same time.
Previously, users could see unstyled pages or broken features until the rollout completed,
because the JavaScript and CSS files a page requested were not always available from the Pod that
handled the request.

Now, in GitLab Helm chart 10.7.0, you can configure Workhorse to serve the static assets of both
versions, so users can keep working without interruption while you upgrade.
This feature is off by default. To turn it on, configure `gitlab.webservice.workhorse.altAssets`
as described in the updated [zero-downtime upgrade procedure](https://docs.gitlab.com/charts/installation/upgrade/#serve-assets-of-both-versions).
The first step of the procedure requires chart 10.7.0 or later, so your upgrade to chart 10.7.0 is only partly covered.
Later upgrades are fully covered.
