# frozen_string_literal: true

class DropSyncWorkItemPositionsFromIssuesTrigger < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::SchemaHelpers

  disable_ddl_transaction!
  milestone '19.8'

  TABLE_NAME = :issues
  TRIGGER_NAME = 'trigger_sync_work_item_positions_from_issues'
  FUNCTION_NAME = 'sync_work_item_positions_from_issues'

  def up
    with_lock_retries do
      execute("DROP TRIGGER IF EXISTS #{TRIGGER_NAME} ON #{TABLE_NAME}")
    end

    drop_function(FUNCTION_NAME, if_exists: true)
  end

  def down
    create_trigger_function(FUNCTION_NAME, replace: true) do
      <<~SQL
        INSERT INTO work_item_positions (
          work_item_id,
          namespace_id,
          relative_positioning_namespace_id,
          relative_position,
          created_at,
          updated_at
        )
        VALUES (
          NEW.id,
          NEW.namespace_id,
          (
            SELECT CASE
              WHEN p.type = 'User' OR p.type IS NULL THEN n.id
              ELSE COALESCE(n.traversal_ids[1], n.id)
            END
            FROM namespaces n
            LEFT JOIN namespaces p ON p.id = n.parent_id
            WHERE n.id = NEW.namespace_id
          ),
          NEW.relative_position,
          NOW(),
          NOW()
        )
        ON CONFLICT (work_item_id)
        DO UPDATE SET
          relative_position = EXCLUDED.relative_position,
          namespace_id = EXCLUDED.namespace_id,
          relative_positioning_namespace_id = EXCLUDED.relative_positioning_namespace_id,
          updated_at = NOW();
        RETURN NULL;
      SQL
    end

    with_lock_retries do
      execute(<<~SQL)
        CREATE OR REPLACE TRIGGER #{TRIGGER_NAME}
        AFTER INSERT OR UPDATE OF relative_position, namespace_id ON #{TABLE_NAME}
        FOR EACH ROW EXECUTE FUNCTION #{FUNCTION_NAME}()
      SQL
    end
  end
end
