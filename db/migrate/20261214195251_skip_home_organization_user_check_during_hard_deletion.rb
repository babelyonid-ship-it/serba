# frozen_string_literal: true

class SkipHomeOrganizationUserCheckDuringHardDeletion < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::SchemaHelpers

  milestone '19.8'

  FUNCTION_NAME = 'prevent_delete_of_home_organization_user'

  # Organizations::HardDeleteService sets the flag with set_config(..., true) so it ends with the
  # transaction. Skipping the lookup there is safe: users.fk_d7b9ff90af still blocks destroying an
  # organization that is some user's home.
  NEW_FUNCTION_BODY = <<~SQL
    IF TG_OP = 'DELETE'
      AND current_setting('organizations.skip_home_organization_user_check', true) = 'true' THEN
      RETURN OLD;
    END IF;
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

  OLD_FUNCTION_BODY = <<~SQL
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
    create_trigger_function(FUNCTION_NAME, replace: true) { NEW_FUNCTION_BODY }
  end

  # @note Reversibility tested on the test database: down restores the function body from
  #   20261123183037, and db/structure.sql matches master after a rollback.
  def down
    create_trigger_function(FUNCTION_NAME, replace: true) { OLD_FUNCTION_BODY }
  end
end
