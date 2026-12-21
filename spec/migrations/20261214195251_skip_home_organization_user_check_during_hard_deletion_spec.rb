# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe SkipHomeOrganizationUserCheckDuringHardDeletion, migration: :gitlab_main_org, feature_category: :organization do
  let(:connection) { ApplicationRecord.connection }
  let(:organizations) { table(:organizations) }
  let(:organization_users) { table(:organization_users) }
  let(:users) { table(:users) }

  let!(:home_organization) { organizations.create!(name: 'Home', path: 'home') }
  let!(:other_organization) { organizations.create!(name: 'Other', path: 'other') }
  let!(:user) do
    users.create!(email: 'user@example.com', username: 'user', projects_limit: 10,
      organization_id: home_organization.id)
  end

  let!(:home_organization_user) do
    organization_users.create!(organization_id: home_organization.id, user_id: user.id)
  end

  def with_skip_setting
    connection.transaction do
      connection.execute("SELECT set_config('organizations.skip_home_organization_user_check', 'true', true)")
      yield
    end
  end

  def skip_setting
    connection.select_value("SELECT current_setting('organizations.skip_home_organization_user_check', true)")
  end

  describe '#up' do
    before do
      migrate!
    end

    it 'prevents deleting the home organization membership without the setting' do
      expect { home_organization_user.delete }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'allows deleting the home organization membership with the setting' do
      expect { with_skip_setting { home_organization_user.delete } }
        .to change { organization_users.count }.by(-1)
    end

    it 'still prevents moving the home organization membership with the setting' do
      expect { with_skip_setting { home_organization_user.update!(organization_id: other_organization.id) } }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'does not keep the setting after the transaction' do
      with_skip_setting { expect(skip_setting).to eq('true') }

      expect(skip_setting).not_to eq('true')
      expect { home_organization_user.delete }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end
  end

  describe '#down' do
    it 'restores the check that ignores the setting' do
      migrate!
      schema_migrate_down!

      expect { with_skip_setting { home_organization_user.delete } }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end
  end
end
