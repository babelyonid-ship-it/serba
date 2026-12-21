---
stage: Security Platform
group: Dependency Firewall
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Dependency firewall cache check
---

Packages restored from the CI/CD cache are not downloaded, so the dependency firewall job proxy
does not evaluate them.
The cache check evaluates them at the start of a job.
The check lists the packages in the restored cache and sends them to the
`POST /projects/:id/dependency_firewall/evaluate_cache` endpoint.
A `blocked` outcome fails the job.
Any other failure prints a `not checked` message and the job continues.

The cache check does not use the job proxy.
It is injected separately, and the job proxy flags do not affect it.
Two feature flags control it:

- `dependency_firewall_cache_check_injection`, for the project, adds the check to the
  `before_script` of each job during pipeline creation.
- `dependency_firewall_cache_evaluation`, for the top-level group, is read by both the
  injection and the endpoint.

The check runs only when the dependency firewall is enforced, not in monitor mode.
It runs first in the `before_script`, before the job proxy bootstrap when the proxy is also
injected, so its request never goes through the job proxy.
It uses the job's own `curl` or `wget`, and the job's own proxy settings.

## Files

The cache check lives in `ee/lib/security/dependency_firewall/cache_check/`:

| Class                | Description |
|----------------------|-------------|
| `CacheCheck::Builder`   | Checks the cache check flags and returns the script to inject. |
| `CacheCheck::Processor` | Prepends the script to the `before_script` of each job. |
| `CacheCheck::Script`    | Assembles the shell from the files below. |

`Builder` and `Processor` subclass the shared classes in
`ee/lib/security/dependency_firewall/job_injection/`, which the job proxy also uses.
`JobInjection::Builder` checks that the dependency firewall is available and that a policy
applies to the project.
`JobInjection::Processor` chooses the jobs to wrap and resolves `default` and `inherit`.

The shell files:

| File                | Description |
|---------------------|-------------|
| `readers/<name>.sh` | Lists the packages in the cache of one package manager. |
| `list.sh`           | Finds the caches that exist, runs their readers in parallel, and filters the result. |
| `check.sh`          | Sends the packages to the endpoint in parallel chunks for each ecosystem, and decides the job result. |

`CacheCheck::Script.script` returns all the files.
`CacheCheck::Script.library` returns the readers and `list.sh`, which define functions
and run nothing.
A caller that needs only the package list can use the library and supply its own check.

## Add a package manager

To add a package manager:

1. Create `readers/<name>.sh` with these functions:

   - `_dfw_c_<name> <root>` prints one `ecosystem name version` line for each package in the cache
     under `<root>`.
   - `_dfw_c_<name>_roots` prints the directories where the cache usually is,
     and the paths that environment variables set.
     Add this function if the reader has more than one possible root.
   - `_dfw_c_detect_<name>` prints `<name> <root>` for each cache that exists.
     To print the lines, call `_dfw_c_emit <name> "$(_dfw_c_<name>_roots)" [subpath]`.

   End the file by registering the reader:

   ```shell
   _dfw_c_readers="${_dfw_c_readers:-} <name>"
   ```

1. Add `<name>` to `READERS` in `cache_check/script.rb`.
1. Add a case for the reader to the table in `cache_check/script_spec.rb`.
   Each case has fixture files and the lines the reader must print.

The check then runs the new reader in parallel with the others.
It sends the packages of the reader as a separate ecosystem group.
When the job step ends, the check removes the functions of the reader.

### Rules for a reader

- Use POSIX `sh`. The script runs in any job image, including BusyBox `ash` and `dash`.
- Use only the tools that `_dfw_c_main` in `check.sh` requires.
- Print `ecosystem name version` separated by single spaces.
  Any other line is skipped and counted in the job log.
- Use an ecosystem that `Security::DependencyFirewall::EvaluatePackageService::ECOSYSTEMS` lists.
  Packages in an ecosystem are checked against data only if the instance synchronizes the
  package metadata for that ecosystem.
- Name each package as the server expects.
  Maven packages use `groupId:artifactId`, and the server normalizes PyPI names.
- Read the cache, not the image.
  A restored CI/CD cache is always inside `$CI_PROJECT_DIR`, so use only roots inside it.
  `_dfw_c_emit` skips an absolute root outside it, and a root that is a symlink to a directory
  outside it. A variable that moves a cache, such as `UV_CACHE_DIR`, counts only when it points
  into the project directory.
  Do not use `$HOME`, or variables that only say where an image keeps its own packages,
  such as `GEM_HOME` or `VIRTUAL_ENV`.
- Name every function `_dfw_c_<name>`, `_dfw_c_<name>_roots`, or `_dfw_c_detect_<name>`.
  The check removes functions by these names.
  A spec fails if any `_dfw_c_` function or variable remains in the shell.
- Guard commands that can fail, such as `grep` without a match.
  The job shell might run with `set -e`, `set -o pipefail`, or `set -u`.
- Do not fail the job. If a reader cannot read a cache, it prints nothing.

## Test and lint

To run the specs:

```shell
bundle exec rspec ee/spec/lib/security/dependency_firewall/cache_check/
```

The specs run each reader on its own against fixture files.
They also check that `READERS` matches the files in `readers/`, that each reader has a fixture
case, and that the assembled script leaves nothing in the shell.

The shell follows the [shell scripting guide](../shell_scripting_guide/_index.md).
The specs run ShellCheck in its default configuration on the assembled script and on each reader.
To format the files, run `shfmt`:

```shell
shfmt -i 2 -ci -ln posix -w ee/lib/security/dependency_firewall/cache_check
```

## Known issues

The check does not run in trigger jobs, in jobs that use `run` steps, or in Windows jobs.
`JobInjection::Processor` skips them, and it detects Windows jobs by their tags or image.
`CacheCheck::Processor` also skips jobs that do not restore a cache: a job with `cache: []`, a job
that has no cache and inherits none, and a job whose caches all use `policy: push`.
When a policy is a variable, such as `policy: $CACHE_POLICY`, the processor cannot know its value,
because it can come from a project, group, or pipeline variable. The processor puts the variable names in
`_dfw_c_policy_vars` before the check, and `check.sh` reads them in the job's shell, as Runner does.
The processor always writes that assignment, empty when no variable is needed, so a CI variable of that name
cannot skip the check.
The job is checked unless every one of those variables is exactly `push`.
A job that restores a cache can still receive `node_modules` from the artifacts of an earlier
job, and the check reads that too.
A job can change the cache or a lockfile after the check runs.
A reader takes names and versions from file names and lockfile content, and does not verify
the files. A user who can change the cache can make it report other packages than it holds.

The npm reader reads `node_modules/.package-lock.json` in the project directory, the packages `npx` installed
in `_npx/` of the npm cache (`.npm/` in the project, or `npm_config_cache`), and the tarballs in that npm
cache (`_cacache`), which `npm ci --cache .npm --prefer-offline` installs from.
It reads workspace dependencies that the root lockfile lists, but not a `node_modules` that
a workspace package installed with its own lockfile. It does not read the Yarn `node_modules` linker.
The pnpm reader reads `node_modules/.pnpm`, the store of pnpm 8, 9, and 10 (`.pnpm-store`), and the
`pnpm dlx` cache. It does not read an install made with `node-linker=hoisted`, which writes plain
`node_modules/<name>/` directories, unless the job also caches `.pnpm-store`.
The pip reader also reads the uv cache (`UV_CACHE_DIR`, `.uv-cache`, `.cache/uv`), where `uvx`
keeps its environments.
The Yarn reader reads the classic and Berry caches and the classic offline mirror (`yarn-offline-mirror`),
when it is in `.yarn-cache`, `.yarn/cache`, or `YARN_CACHE_FOLDER`. A mirror in another directory is not read.
It skips a scoped package in an offline mirror, because the file name writes the scope's slash as a dash
and the real name is inside a compressed file.
The Go reader reads the module cache (`GOMODCACHE`, `GOPATH`, `.go/pkg/mod`).
The Cargo reader reads the registry cache (`CARGO_HOME`, `.cargo`).
The pip reader also reads the Poetry cache and virtualenvs (`POETRY_CACHE_DIR`, `POETRY_VIRTUALENVS_PATH`,
`.cache/pypoetry`) and the Pipenv virtualenvs (`WORKON_HOME`, `.local/share/virtualenvs`).
The readers do not read a Go `vendor` directory, a Cargo `vendor` directory, or the pip cache that Pipenv keeps.
Like the npm cache, the Go module cache and the Poetry cache keep every version they have downloaded until they are cleared,
so a version that the project no longer uses is still checked, and fails the job when it is blocked.

The check runs before the job proxy bootstrap, which installs `wget` and `ca-certificates` when
they are missing. On an image with neither `curl` nor `wget`, the check prints `not checked` and the
job continues.
BusyBox `wget` does not verify TLS certificates, so with BusyBox `wget` and no `curl`, the check
prints `not checked` and does not send the job token.
The request trusts the CA file in `CI_SERVER_TLS_CA_FILE` when the job has one.

The endpoint counts each package against the `dependency_firewall_cache_evaluation` rate limit.
It is separate from the `dependency_firewall_evaluation` limit, so a large cache cannot make the
job proxy block other downloads with a `429`.
The limit is 5,000 packages a minute for each project, pipeline, and user by default, so all the jobs of a
pipeline spend the same bucket.
An administrator can change the `dependency_firewall_cache_evaluation_limit`
[application setting](../../api/settings.md#available-settings), and `0` disables the limit.
When a pipeline reaches the limit, the endpoint returns `429`. The check tries that request again twice, 30 seconds apart.
The last try comes 60 seconds after the first `429`, which is the length of the limit window.
If it is still refused, the check prints a `not checked` message, then a `WARNING` line
with the number of packages that were not evaluated, and it starts no further group of requests.
A throttled run adds at most 60 seconds of waiting for each group of four requests that was sent.
A large cache, or many jobs restoring large caches at once, can reach the limit, and the job
continues without those packages checked.
This is an accepted risk.
The check fails open, so a user who controls a job's cache, or another job in the same pipeline,
can fill the limit on purpose, and the packages then come back as `not checked`.
The jobs of a pipeline share the limit, and a refused request does not move the window, so the retries do not close this.
Only failing the job would, and that is a policy decision.
The npm cache counts every version it holds, including old ones that `npm ci` does not install,
because npm does not remove old tarballs from `_cacache`. A cache that is kept for a long-lived branch
can therefore reach the limit sooner, and a blocked old version fails the job.
The endpoint refuses a request of more than 500 packages with `400`, which is the size of each
call the check sends.
To measure how often this happens, count `429` responses to the endpoint in `api_json.log`.

## Troubleshooting

To find out why a job did not check its packages, start with the job log.
Each `not checked` message gives the number of packages and the reason.

| Message ends with                                    | Description |
|------------------------------------------------------|-------------|
| `HTTP 503, dependency_firewall_evaluation_failed`    | The evaluation of at least one package failed. The endpoint does not return a partial verdict. |
| `HTTP 422, dependency_firewall_not_enforced`         | The dependency firewall is not enforced for the project. |
| `HTTP 429`                                           | The pipeline reached the `dependency_firewall_cache_evaluation` rate limit. |
| `HTTP 403`                                           | The job token belongs to another project. |
| `HTTP 404`                                           | The feature flags are off for the top-level group, or the dependency firewall is not available. |
| `unexpected response`                                | The response had no verdict, for example a page from a proxy. |
| `is not available` or `no temporary directory`       | The job image lacks a tool that the check requires, or the job cannot create a temporary directory. |
| `neither curl nor wget is available`                 | The job image has no HTTP client. |
| A `wget` or `curl` error such as `Connection refused` | The job cannot reach GitLab. |

When GitLab returns a request ID, the message ends with `request id <id>`.
To find the server log lines for that request, search for the ID in `api_json.log` and
`application_json.log`:

```shell
grep <request-id> /var/log/gitlab/gitlab-rails/api_json.log /var/log/gitlab/gitlab-rails/application_json.log
```

`api_json.log` has the request, its status, and its duration.
`application_json.log` has one `dependency_firewall_cache_evaluation` event for the request,
and one `dependency_firewall_evaluation` event for each package.
BusyBox `wget` shows the HTTP status but not the request ID.

To print more, set the CI/CD variable `DEPENDENCY_FIREWALL_DEBUG` to `true` for the pipeline.
The check then prints the caches it found and the number of packages for each ecosystem.
For each request, it prints the HTTP status, the duration, and the request ID.
