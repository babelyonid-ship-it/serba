# frozen_string_literal: true

class AddTriggerToPreventDeleteOfHomeOrganizationUser < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::SchemaHelpers

  milestone '19.7'

  TRIGGER_NAME = 'prevent_delete_of_home_organization_user_before_destroy'
  FUNCTION_NAME = 'prevent_delete_of_home_organization_user'

  # A user delete cascades here after the users row is gone, so the lookup is NULL and allowed.
  # UPDATE OF fires even for unchanged values, so those pass. FOR SHARE waits for a concurrent
  # users.organization_id change and reads the committed value.
  FUNCTION_BODY = <<~SQL
    IF TG_OP = 'UPDATE'
      AND (NEW.organization_id, NEW.user_id) IS NOT DISTINCT FROM (OLD.organization_id, OLD.user_id) THEN
      RETURN NEW;
    END IF;
    IF (SELECT organization_id FROM users WHERE id = OLD.user_id FOR SHARE) = OLD.organization_id THEN
      RAISE EXCEPTION 'Removing a user''s home Organization membership is not allowed.';
    END IF;
    IF TG_OP = 'DELETE' THEN
      RETURN OLD;
    END IF;
    RETURN NEW;
  SQL

  def up
    create_trigger_function(FUNCTION_NAME) { FUNCTION_BODY }
    create_trigger(:organization_users, TRIGGER_NAME, FUNCTION_NAME,
      fires: 'BEFORE DELETE OR UPDATE OF organization_id, user_id')
  end

  # @note Reversibility tested on the main test database: down drops the trigger and function,
  #   and up recreates them with the same definitions as db/structure.sql.
  def down
    drop_trigger(:organization_users, TRIGGER_NAME)
    drop_function(FUNCTION_NAME)
  end
end
