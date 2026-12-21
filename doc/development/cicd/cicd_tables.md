---
stage: Verify
group: Pipeline Execution
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: Add new tables to the CI database
---

The [pipeline data partitioning](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/ci_data_decay/pipeline_partitioning/)
design document describes how to partition existing tables in the CI domain. However,
you still need to add tables for new features. Sometimes these tables hold
references to larger tables that need to be partitioned. To reduce future
work, all tables that use a `belongs_to` association to partitionable tables
should be partitioned from the start.

## Create a new routing table

Here is an example on how to use database helpers to create a new table and foreign keys:

```ruby
  include Gitlab::Database::PartitioningMigrationHelpers
  disable_ddl_transaction!

  def up
    create_table(:p_ci_examples, primary_key: [:id, :partition_id], options: 'PARTITION BY LIST (partition_id)', if_not_exists: true) do |t|
      t.bigserial :id, null: false
      t.bigint :partition_id, null: false
      t.bigint :build_id, null: false
    end

    add_concurrent_partitioned_foreign_key(
      :p_ci_examples, :p_ci_builds,
      column: [:partition_id, :build_id],
      target_column: [:partition_id, :id],
      on_update: :cascade,
      on_delete: :cascade
    )
  end

  def down
    drop_table :p_ci_examples
  end
```

This table is called a routing table and it does not hold any data. The
data is stored in partitions.

When creating the routing table:

- The table name must start with the `p_` prefix. There are analyzers in place to ensure that all queries go
  through the routing tables and do not access the partitions directly.
- Each new table needs a `partition_id` column and its value must equal
  the value from the related association. In this example, that is `p_ci_builds`. All resources
  belonging to a pipeline share the same `partition_id` value.
- The primary key must have the columns ordered this way to allow efficient
  search only by `id`.
- The foreign key constraint must include the `ON UPDATE CASCADE` option because
  the `partition_id` value should be able to update it for re-balancing the
  partitions.

## Create the first partition

Usually, you rely on the application to create the initial partition at boot time.
However, due to the high traffic on the CI tables and the large number of nodes,
it can be difficult to acquire a lock on the referenced table.
Consequently, during deployment, a node may fail to start.
To prevent this failure, you must ensure that the partition is already in place before
the application runs:

```ruby
  disable_ddl_transaction!

  def up
    with_lock_retries do
      connection.execute(<<~SQL)
        LOCK TABLE p_ci_builds IN SHARE ROW EXCLUSIVE MODE;
        LOCK TABLE ONLY p_ci_examples IN ACCESS EXCLUSIVE MODE;
      SQL

      connection.execute(<<~SQL)
        CREATE TABLE IF NOT EXISTS gitlab_partitions_dynamic.ci_examples_100
          PARTITION OF p_ci_examples
          FOR VALUES IN (100);
      SQL
    end
  end
```

Partitions are created in `gitlab_partitions_dynamic` schema.

When creating a partition, remember:

- Partition names do not use the `p_` prefix.
- The starting value for `partition_id` is `100`.

## Cascade the partition value

To cascade the partition value, include `Ci::Partitionable` and define a composite foreign key
on the parent `belongs_to` association so ActiveRecord sets `partition_id` automatically:

```ruby
class Ci::Example < Ci::ApplicationRecord
  include Ci::Partitionable

  self.table_name = :p_ci_examples
  self.primary_key = :id

  belongs_to :build,
    class_name: 'Ci::Build',
    foreign_key: [:build_id, :partition_id],
    primary_key: [:id, :partition_id],
    inverse_of: :examples

  partitionable partitioned: true
end
```

Define the matching composite foreign key association on the parent model:

```ruby
class Ci::Build < Ci::Processable
  has_many :examples,
    class_name: 'Ci::Example',
    foreign_key: [:build_id, :partition_id],
    primary_key: [:id, :partition_id],
    inverse_of: :build
end
```

## Manage partitions

You must add the model to the [`PARTITIONABLE_MODELS`](https://gitlab.com/gitlab-org/gitlab/-/blob/master/app/models/concerns/ci/partitionable/testing.rb)
list.
`Ci::Partitionable` raises an error in development and test when a model is not in that list.
`spec/db/schema_spec.rb` also uses the list to verify that composite primary keys put `partition_id` last.

With `partitioned: true`, the partition manager creates the table's partitions, including the first one if it's missing.
You must also register the model in the
[`postgres_partitioning.rb`](https://gitlab.com/gitlab-org/gitlab/-/blob/920147293ae304639915f66b260dc14e4f629850/config/initializers/postgres_partitioning.rb)
initializer.

### Detach archived partitions

Use `partitioned: { detach_archived: true }` only for disposable data that is safe to delete
after the pipelines that use it are archived.
Data that must persist belongs on `Ci::Build` for jobs, or on `Ci::PipelineMetadata` for pipelines.

> [!warning]
> After the [post-detach retention](../database/partitioning/date_range.md#post-detach-retention) period,
> the partition manager permanently deletes the rows of a detached partition.
> Archived pipelines remain visible in the UI, but their rows in this table are gone.

With this option, the partition manager also detaches the table's oldest partitions
after all the CI partitions they hold are archived:

```ruby
partitionable partitioned: { detach_archived: true }
```

The partition manager never detaches the latest partition.
The partition manager stops at the first partition that holds a CI partition that is not archived.

If another table has a foreign key to this table, the partition manager detaches a partition only after
that table drops its partition for the same CI partitions.
If that table never detaches its partitions, the partition manager never detaches this table's partitions either.
