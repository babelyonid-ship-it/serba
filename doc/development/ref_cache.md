---
stage: Create
group: Source Code
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Repository ref cache
---

The repository ref cache stores the branch and tag names of a project repository in Redis.
Rails reads names from the cache instead of calling Gitaly `ListRefs` each time,
and updates the cache on every push instead of expiring it.

The cache is implemented in `Gitlab::Repositories::RebuildableSetCache` and is behind the
`ref_cache_with_rebuild_queue` feature flag. When the flag is disabled for a project,
`Repository` uses `Gitlab::RepositorySetCache`, which expires the whole set on every push.

## Redis keys

All keys are in the `Gitlab::Redis::RepositoryCache` instance. Each project repository has
four keys per ref type (`branch_names` or `tag_names`):

| Key | Type | TTL | Purpose |
|-----|------|-----|---------|
| `cache:gitlab:<type>:<full_path>:{<project_id>}:set` | Set | 2 weeks | The cached ref names. |
| `cache:gitlab:<type>:trusted:<full_path>:{<project_id>}` | String | 6 hours, plus up to 30 minutes of jitter | Marks the set as safe to read. |
| `cache:gitlab:<type>:rebuild:<full_path>:{<project_id>}` | String | 10 minutes | Rebuild lock. Only one rebuild runs at a time. |
| `cache:gitlab:<type>:pending:<full_path>:{<project_id>}` | List | 10 minutes | Ref changes that arrive while a rebuild runs. |

The `{<project_id>}` hash tag puts all four keys in the same Redis Cluster slot.
The multi-key Lua scripts and `MULTI` transactions require this, because they read or write more than one key.
Repositories without a project, such as personal snippet repositories, cannot use this cache.
Project wiki, project snippet, and design management repositories also use the cache.
Pushes update only project repositories in place.
For the other repositories, `Repositories::PostReceiveWorker` expires the cache on every push.

## Trust

Reads only use the set when it is trusted. A set is trusted when:

- The trust key is `1` and the set exists, or
- The trust key is `empty`. Redis cannot store an empty set, so this value marks a
  repository that has no branches or tags.

When the set is not trusted, the read falls back to Gitaly and starts a rebuild.

Trust is revoked when:

- The trust key expires, after at most 6.5 hours. The next read then rebuilds the set inline,
  which limits how long a wrong cache can survive.
- A push adds a ref but the set does not exist, for example because Redis evicted it.
- A Redis error occurs while updating the set, which might leave it partially written.
- The cache is expired explicitly, for example by `Repository#expire_branches_cache`.
  The set and the trust key are deleted together.

## Push path

`PostReceiveService` calls `Gitlab::Repositories::RefCacheUpdateService` during the internal
post-receive API request, before it schedules `Repositories::PostReceiveWorker`.
The service calls `Repository#incremental_ref_cache_update` for each changed branch or tag.
With the flag enabled, `Repositories::PostReceiveWorker` does not expire the branch and tag caches.

Each change is applied in one of two ways:

- Direct update, when no rebuild is running: a Lua script adds or removes the name only if the set
  exists. Adding to a missing set revokes trust instead of creating a set that holds a single name.
- Dual write, when a rebuild is running: the change is first pushed to the pending list, as `+name`
  or `-name`, and then applied to the set. The rebuild uses the pending list to include changes that
  happened while it read from Gitaly.

## Rebuild

A read of an untrusted cache rebuilds it:

1. Take the rebuild lock (`SET ... NX EX 600`). If another request holds the lock,
   return the Gitaly result without writing to the cache.
1. Read the cache again. If another rebuild finished in the meantime, return its trusted set.
1. Revoke trust, clear the pending list, and read the ref names from Gitaly.
1. Pre-drain: pop the pending events and apply them to the Gitaly result.
1. Replace the set in one `MULTI`: `UNLINK`, `SADD` in batches of 1,000, and `EXPIRE`.
1. Post-drain: pop events that arrived during the overwrite and apply them to the set.
1. Grant trust with a Lua script. Trust is skipped if events are still pending or the set size
   does not match the expected size. The next read then rebuilds again.
1. Release the lock.

A rebuild that crashes keeps the lock for at most 10 minutes. During that time, reads go to Gitaly.

## Observability

Metrics are listed in [GitLab Prometheus metrics](../administration/monitoring/prometheus/gitlab_metrics.md):

- `gitlab_ref_cache_operations_total`: reads, updates, and rebuilds by outcome.
  The hit rate is `fetch`, `search`, and `include` operations with `status="hit"`.
- `gitlab_ref_cache_trust_events_total`: trust granted, revoked, or skipped.

For GitLab.com, see the
[ref cache dashboard](https://dashboards.gitlab.net/d/source-code-management-ref-cache/source-code-management3a-rebuildable-ref-cache) (internal).

Errors are always logged to `application_json.log` with
`class: Gitlab::Repositories::RebuildableSetCache`. The `message` is the event name, for example
`rebuild_failed`, `simple_update_failed`, or `dual_write_failed`. Details are in the
`rebuildable_cache` field.

To also log misses, each rebuild step, ref updates, and hits on full list reads (`fetch`), enable
the `ref_cache_verbose_logging` feature flag for the project.
`search` and `try_include?` hits only increment `gitlab_ref_cache_operations_total` and are not logged.

## Inspect the cache for one project

In a Rails console:

```ruby
project = Project.find_by_full_path('group/project')
cache = Gitlab::Repositories::RebuildableSetCache.new(project.repository)

cache.trusted?('branch_names')    # Is the set safe to read?
cache.rebuilding?('branch_names') # Is the rebuild lock held?
```

To force a rebuild on the next read, expire the cache. This deletes the set and the trust key:

```ruby
cache.expire('branch_names', 'tag_names')
```
