---
stage: Tenant Scale
group: Organizations
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: 'Development Guidelines: Organization data isolation'
title: Organization data isolation
---

The `gitlab-database-data_isolation` gem provides row-level
data isolation for shared tables. It's the query-scoping mechanism
behind [Organization isolation](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/organization/isolation/),
and is a prerequisite for [Protocells](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/protocells/).

Data isolation was [introduced](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/226037) in GitLab 19.0.
Query scoping is opt-in for each code path.

## Purpose of data isolation

An organization acts like a container for customer data: All data for a customer belongs
to one organization. Organizations are isolated by design: An organization can't reference
data in another organization.

GitLab uses shared infrastructure: One GitLab instance can have one or more organizations.
This means we need a mechanism to ensure that data from one organization cannot leak into
another organization.

The `gitlab-database-data_isolation` gem prevents this behavior by transparently rewriting
`ActiveRecord` queries against tables that have a [sharding key](../database/database_dictionary.md#sharding-key-fields)
configured.

It works by injecting an additional `WHERE` clause on the `FROM` table before the query
is sent to the database. For example:

```sql
SELECT "users"."id" FROM "users" WHERE "users"."username" = 'some_user'
# Scoped:
SELECT "users"."id" FROM "users" WHERE "users"."username" = 'some_user' AND "users"."organization_id" = 1000
```

## Implementation

- The code is implemented as a gem and is available in [`gems/gitlab-database-data_isolation`](https://gitlab.com/gitlab-org/gitlab/-/tree/master/gems/gitlab-database-data_isolation).
- The gem supports different strategies. It uses the Arel strategy, which operates on the query representation used by ActiveRecord.
- In [`config/initializers/gitlab_database_data_isolation.rb`](https://gitlab.com/gitlab-org/gitlab/-/blob/master/config/initializers/gitlab_database_data_isolation.rb), the gem is wired
  into the monolith.

## Usage

[Architecture decision record (ADR) 019](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/organization/decisions/019_isolation_severance_process/)
defines the scope of Organization isolation.

Query scoping is opt-in for each code path:

- Scope a code path only when cross-organization data access would be visible to users.
- A code path that is already limited to a group or a project does not require organization scoping.
- A scoped query has an extra organization filter only for isolated organizations.
  Query plans and query counts can differ between organizations.

`Current.organization` does not define the isolation boundary.
Queries are scoped only when [`Current.data_context`](_index.md#currentdata_context) resolves
to an isolated organization.
When `Current.data_context` is not set, or resolves to a user or to nothing, queries are not scoped.

Not every code path sets `Current.data_context`.
For example, Grape API requests are not scoped yet.
For the list, see [Where `Current.data_context` is set](_index.md#where-currentdata_context-is-set).
Sidekiq jobs run with the data context of the code that enqueued them.
A job that is enqueued without a data context, such as a cron job, is not scoped.
Other code that runs outside a request, such as Rake tasks and the Rails console, is not scoped either.

To choose a method, check the [sharding keys](../database/database_dictionary.md#sharding-key-fields)
of the table that the code path reads:

| Table                      | Method |
|----------------------------|--------|
| One sharding key           | A `Gitlab::Organizations::Isolation.allow_query_scoping` block. |
| More than one sharding key | An explicit filter, with `Gitlab::Organizations::Isolation.isolated_organization` as the condition. |

### Tables with one sharding key

Wrap the code in a `Gitlab::Organizations::Isolation.allow_query_scoping` block:

```ruby
Gitlab::Organizations::Isolation.allow_query_scoping do
  SomeFinder.new.execute.to_a
end
```

- The block allows query scoping but doesn't guarantee it.
  The data context must also resolve to an isolated organization.
- The block must cover the code that runs the query.
  A relation is lazy: a relation that is created inside the block and loaded after the block is not scoped.

### Tables with more than one sharding key

The gem does not scope tables with more than one sharding key, such as `todos`.
A scope for these tables requires an `OR` condition across the keys, which
[performs poorly](https://gitlab.com/gitlab-org/gitlab/-/issues/594726).

For these tables, add an explicit filter to the code path.
Use `Gitlab::Organizations::Isolation.isolated_organization` as the condition:

```ruby
def by_organization(items)
  organization = ::Gitlab::Organizations::Isolation.isolated_organization
  return items unless organization

  items.for_organization(organization.id)
end
```

`Isolation.isolated_organization` returns the organization that `Current.data_context` resolves to.
The method returns `nil` when the data context is not set or does not resolve to an isolated organization.

Use `Isolation.isolated_organization` for the following purposes:

- The condition for an explicit organization filter
- Code that requires the organization and not a scoped query, for example to build a cache key

Do not use the following as the condition for an explicit filter:

- `Current.organization`. A non-isolated organization is not a boundary, and the home organization
  of an isolated user takes precedence over the organization of the request.
- `Isolation.enabled?`. This method is true only inside an `allow_query_scoping` block.
  An explicit filter does not depend on that block.

## Known issues

- Only queries processed by ActiveRecord are supported.
- `UPDATE`, `DELETE`, and `INSERT` statements are not isolated.
- Tables with more than one sharding key, such as `snippets` and `web_hooks`, are not isolated.

## Example

```ruby
my_org = Organizations::Organization.find_or_create_by!(path: 'my-org') { |org| org.name = 'My Org' }
my_org.mark_as_isolated!

Current.data_context = Gitlab::Current::DataContext.new(organization: my_org)

# No scoping by default:
Group.count # SELECT COUNT(*) FROM "namespaces" WHERE "namespaces"."type" = 'Group'

# Now it will scope to the my_org Organization
Gitlab::Organizations::Isolation.allow_query_scoping do
  # SELECT COUNT(*) FROM "namespaces" WHERE "namespaces"."type" = 'Group' AND "namespaces"."organization_id" = 1001
  Group.count
end
```
