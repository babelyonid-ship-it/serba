---
title: GitLab Runner 19.7
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated, gitlab_dedicated_for_government ]
stage: verify
documentation_link: https://docs.gitlab.com/runner
work_item: https://gitlab.com/gitlab-org/gitlab-runner/-/issues/?milestone_title=19.7&state=closed
categories: [ GitLab Runner Core ]
level: secondary
---

GitLab Runner 19.7 is also available today! GitLab Runner is the highly scalable build agent that runs your CI/CD jobs and sends the results back to a GitLab instance. GitLab Runner works in conjunction with GitLab CI/CD, the open-source continuous integration service included with GitLab.

**What's New**

- [Document the `proc_mount` option of the Kubernetes executor container security contexts](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40022)
- [Add a `system_id` label to `gitlab_runner_concurrent`](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39950)

**Bug Fixes**

- [Kubernetes executor `FF_CONCRETE` jobs never start with a `pod failed to become attachable` error when `FF_WAIT_FOR_POD_TO_BE_REACHABLE` is enabled](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40787)
- [A job that requests a build container user not listed in `allowed_users` fails as a runner system failure instead of a configuration error](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40506)
- [Jobs on Kubernetes pods that use `hostUsers: false` start late because the runner lists all namespace events for each pending pod](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40375)
- [The runner manager leaks goroutines and memory until `OOMKilled` in GitLab Runner 19.5.1 with the Kubernetes executor](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40285)
- [With `FF_CONCRETE`, `pre_clone_script` and `post_clone_script` ignore the job `PATH`, and use `:` as the `PATH` separator on Windows](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40283)
- [The `normal` Git submodule strategy recurses when it should not](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40257)
- [A `docker+machine` job waits forever in `Preparing` after another job takes the VM created for it](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40224)
- [With `clean_git_config`, `GIT_STRATEGY: fetch` loses the core settings that Git probes at initialization (`core.filemode`, `core.ignorecase`, `core.symlinks`)](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40222)
- [The Concrete dispatch build container log stream ignores Kubernetes `retry_limits`](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40205)
- [The instance executor never shows the `use_common_build_dir has no effect` warning](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40194)
- [An invalid Docker `memory` or `memory_swap` value terminates the whole runner with a `FATAL` error and leaves the job running](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40193)
- [The final job status is never sent when trace `PATCH` responses are lost, leaving successful jobs stuck in the `running` state](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40158)
- [Docker executor jobs that run longer than `prepare_timeout` fail at the artifact, cache, or cleanup stage](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40113)
- [Parallel cache and artifact downloads can mix two versions of an object replaced mid-download](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40109)
- [The `docker-windows` executor fails every job with an `unsupported Windows version` error on Windows builds the runner does not recognize, even when `helper_image` is set](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39956)
- [Kubernetes executor job cancellation terminates no processes when the build container kernel lacks `CONFIG_PROC_CHILDREN`](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39713)
- [Retried artifact uploads can build a different archive than the first attempt and fail as a conflict. To make retries identical when `FASTZIP_ARCHIVER_CONCURRENCY` is above 1, turn on the `FF_USE_FASTZIP_STABLE_FILE_ORDER` feature flag](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39686)
- [Artifact uploads that GitLab rejects with `409 Conflict` retry three times, then fail with a misleading `upload failed with no response from coordinator` error](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39685)
- [The Kubernetes executor creates duplicate pod disruption budget (PDB) matches for concurrent job pods, leading to pod eviction](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39549)
- [With `custom_build_dir` turned on and a non-root `pod_security_context`, jobs fail with a `chown` permission error](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39265)
- [The `virtualbox` executor uses full paths when it runs system tasks](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39219)
- [Runner verification fails with a panic when it receives an invalid JSON response](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39125)
- [With the Docker executor, turning off the {{< ui text="CICD|Use separate caches for protected branches" >}} setting has no effect on cache volumes after an upgrade to GitLab Runner 18.3](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39029)
- [The runner `unregister` command creates a `.runner_system_id` file when none exists](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38722)
- [Runner registration with `--template-config` shows the wrong error message when the template file is not found](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38662)
- [On Windows, debug messages are not logged to the Windows event log](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38641)
- [The Docker Autoscaler executor does not reuse available volumes](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/37906)
- [Jobs hang until timeout with the Kubernetes executor because of a newline break in `command_exit_code`](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/35976)
- [The `gitlab-runner install` command applies a restrictive `umask` to the `systemd` service unit, so `systemd` warns that the unit is world-inaccessible](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/29497)
- [A `.git/logs/HEAD.lock` warning appears on every subsequent run after you cancel a job](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/29187)
- [The runner logs a misleading `Could not create cache adapter` error for each job when `[runners.cache]` has no `Type`](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/27610)

The list of all changes is in the GitLab Runner [CHANGELOG](https://gitlab.com/gitlab-org/gitlab-runner/blob/19-7-stable/CHANGELOG.md).
