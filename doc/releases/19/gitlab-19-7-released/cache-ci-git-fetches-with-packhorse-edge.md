---
title: "Speed up CI/CD clones with Packhorse Edge"
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: tenant_scale
documentation_link: "https://docs.gitlab.com/packhorse/"
work_item: https://gitlab.com/gitlab-org/packhorse/-/work_items/277
categories: [ Gitaly ]
level: primary
---

In previous versions of GitLab, every CI/CD job independently cloned your repository.
When a pipeline started hundreds of jobs at once, each job repeated the same clone,
so large pipelines were slow to start.

Now you can run Packhorse Edge, a caching proxy for Git fetches, in your Kubernetes cluster
in front of your runners.
Packhorse Edge is in beta on GitLab.com, GitLab Self-Managed, and GitLab Dedicated.
Packhorse Edge fetches each commit from your GitLab instance once and serves fresh clones of
allowlisted repositories from local disk.
In Packhorse Edge tests:

- Cached clones took about 97% less time: about two seconds instead of 72.
- Up to 1,024 jobs cloned the same new commit at once, with no failures.
- Clone and fetch traffic dropped by up to 95% for our design partners.

Results vary with how your pipelines access your repositories and with your infrastructure.
Packhorse Edge caches shallow clones over HTTP(S), which GitLab CI/CD uses by default.
Fetches over SSH bypass the cache.

Share feedback in [issue 277](https://gitlab.com/gitlab-org/packhorse/-/work_items/277).
